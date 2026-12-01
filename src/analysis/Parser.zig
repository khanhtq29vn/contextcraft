//! Per-file syntax analysis with separate retained and temporary storage.

const std = @import("std");
const ts = @import("tree_sitter");
const regex = @import("regex");
const Query = @import("Query.zig");
const embedded = @import("../languages/embedded.zig");
const languages = @import("../languages/registry.zig");
const Outline = @import("Outline.zig");
const node = @import("../syntax/node.zig");
const Reference = @import("references.zig").Reference;
const Context = @import("ReferenceContext.zig");
const references = @import("../languages/references.zig");
const Definition = @import("Definition.zig");

pub const Result = struct {
    outline: Outline,
    references: []const Reference,
    definitions: []const @import("Definition.zig") = &.{},
};

pub const Error = Query.Error || std.mem.Allocator.Error || error{
    InputTooLarge,
    InvalidUtf8,
    InvalidGrammar,
    ParseFailed,
    QueryMatchLimitExceeded,
};

const Parser = @This();

// One Parser is a sequential worker. Native handles never escape analyze().
parser: *ts.TSParser,
queries: [languages.descriptors.len]?*Query = @splat(null),
owns_queries: bool = true,
predicate_scratch: ?regex.Scratch = null,
predicate_capacity: regex.program.Capacity = .{ .states = 0, .classes = 0, .dfa_states = 256 },

pub fn init() Error!Parser {
    return .{ .parser = ts.ts_parser_new() orelse return error.OutOfMemory };
}

pub fn deinit(self: *Parser) void {
    if (self.owns_queries) for (self.queries) |query| {
        if (query) |value| {
            value.deinit();
            std.heap.c_allocator.destroy(value);
        }
    };

    if (self.predicate_scratch) |*scratch| scratch.deinit(std.heap.c_allocator);
    ts.ts_parser_delete(self.parser);
    self.* = undefined;
}

/// Prepare shared immutable query handles before starting syntax workers.
pub fn prepare(self: *Parser, language: languages.Id) Error!void {
    _ = try self.compiledQuery(language, languages.get(language).grammar() orelse return error.InvalidGrammar);

    for (embedded.dependencies(language)) |dependency| _ = try self.compiledQuery(dependency, languages.get(dependency).grammar() orelse return error.InvalidGrammar);
}

/// Inspect fence labels before sharing immutable queries with syntax workers.
/// Embedded files can contain further fences. Scanning labels is conservative.
pub fn prepareSource(self: *Parser, language: languages.Id, source: []const u8) Error!void {
    try self.prepare(language);
    try embedded.prepareSource(self, language, source);
}

pub fn shareQueries(self: *Parser, owner: *const Parser) void {
    std.debug.assert(!self.owns_queries or std.mem.allEqual(?*Query, &self.queries, null));
    self.queries = owner.queries;
    self.owns_queries = false;
}

fn compiledQuery(self: *Parser, language: languages.Id, grammar: *const ts.TSLanguage) Error!*Query {
    const slot = &self.queries[@backingInt(language)];
    if (slot.*) |query| return query;
    if (!self.owns_queries) return error.InvalidQuery;
    const query = try std.heap.c_allocator.create(Query);
    errdefer std.heap.c_allocator.destroy(query);
    query.* = try Query.init(grammar, languages.get(language).query);
    slot.* = query;

    return query;
}

fn preparePredicates(self: *Parser, query: *const Query) Error!void {
    if (query.capacity.states == 0) return;
    const capacity = self.predicate_capacity.max(query.capacity);
    if (self.predicate_scratch != null and std.meta.eql(capacity, self.predicate_capacity)) return;
    var replacement = try regex.Scratch.initCapacity(std.heap.c_allocator, capacity);
    replacement.step_budget = 10_000_000;
    if (self.predicate_scratch) |*scratch| scratch.deinit(std.heap.c_allocator);
    self.predicate_scratch = replacement;
    self.predicate_capacity = capacity;
}

/// Result buffers use `storage`. Reference strings borrow `source`.
/// Both must survive the result. Use an arena for storage: failed analysis may
/// leave partial allocations there. Scratch must be distinct and can be reset
/// immediately after this call. No native nodes or handles escape the call.
pub fn analyze(self: *Parser, storage: std.mem.Allocator, scratch: std.mem.Allocator, language: languages.Id, source: []const u8) Error!Result {
    return self.analyzeInner(storage, scratch, language, source, 0);
}

fn analyzeInner(self: *Parser, storage: std.mem.Allocator, scratch: std.mem.Allocator, language: languages.Id, source: []const u8, depth: usize) Error!Result {
    if (source.len > std.math.maxInt(u32)) return error.InputTooLarge;
    if (!std.unicode.utf8ValidateSlice(source)) return error.InvalidUtf8;

    const grammar = languages.get(language).grammar() orelse return error.InvalidGrammar;
    if (!ts.ts_parser_set_language(self.parser, grammar)) return error.InvalidGrammar;
    // A failed or interrupted prior parse must not retain continuation state.
    ts.ts_parser_reset(self.parser);
    const tree = ts.ts_parser_parse_string(self.parser, null, source.ptr, @intCast(source.len)) orelse return error.ParseFailed;
    defer ts.ts_tree_delete(tree);
    const query = try self.compiledQuery(language, grammar);
    try self.preparePredicates(query);

    // Keep the cursor scoped to the tree. No cursor retains a deleted tree.
    const cursor = ts.ts_query_cursor_new() orelse return error.OutOfMemory;
    defer ts.ts_query_cursor_delete(cursor);

    const root = ts.ts_tree_root_node(tree);
    ts.ts_query_cursor_exec(cursor, query.handle, root);
    var outline: Outline.Builder = .{};
    var segments: std.ArrayList(embedded.Segment) = .empty;
    var candidates: std.ArrayList(references.Candidate) = .empty;
    var embedded_errors = false;
    var context: Context = .{ .storage = storage, .scratch = scratch, .language = language, .source = source, .root = root };
    var matched: ts.TSQueryMatch = undefined;

    while (ts.ts_query_cursor_next_match(cursor, &matched)) {
        if (!try query.allows(matched, source, if (self.predicate_scratch) |*predicate_scratch| predicate_scratch else null)) continue;
        var start: ?ts.TSNode = null;
        var end: ?ts.TSNode = null;
        var inclusive = false;

        for (matched.captures[0..matched.capture_count]) |capture| {
            const action = query.captures[capture.index];
            if (action == .ignore) continue;
            const range = node.span(capture.node);
            if (!range.valid(source)) continue;

            switch (action) {
                .imports => try outline.imports.append(scratch, range),
                .documentation => {
                    if (languages.get(language).documentation == .all or isDocumentation(source[range.start..range.end])) try outline.documentation.append(scratch, range);
                },
                .extra => try outline.extras.append(scratch, range),
                .header_start => start = capture.node,
                .header_end => end = capture.node,
                .header_end_inclusive => {
                    end = capture.node;
                    inclusive = true;
                },
                .embedded => {
                    if (depth < 8) {
                        const name = query.captureName(capture.index);
                        if (embedded.segment(language, capture.node, name, source)) |segment| try segments.append(scratch, segment);
                    }
                },
                .reference => try candidates.append(scratch, .{ .node = capture.node, .span = range }),
                .ignore => unreachable,
            }
        }

        if (start) |first| {
            if (end) |last| {
                const same = ts.ts_node_eq(first, last);
                const range: Outline.Span = .{
                    .start = ts.ts_node_start_byte(first),
                    .end = if (same or inclusive) ts.ts_node_end_byte(last) else ts.ts_node_start_byte(last),
                };

                if (!range.valid(source)) continue;
                if (!@import("../languages/outline.zig").allows(language, first, last, inclusive, source)) continue;

                try outline.signatures.append(scratch, range);
            }
        }
    }

    if (ts.ts_query_cursor_did_exceed_match_limit(cursor)) return error.QueryMatchLimitExceeded;

    for (segments.items) |segment| {
        const result = try self.analyzeInner(storage, scratch, segment.language, source[segment.span.start..segment.span.end], depth + 1);
        embedded_errors = embedded_errors or result.outline.has_syntax_errors;

        for (result.references) |reference| try context.references.append(scratch, reference.shifted(segment.span.start));

        for (result.definitions) |definition| {
            var shifted = definition;
            shifted.span.start += segment.span.start;
            shifted.span.end += segment.span.start;
            try context.definitions.append(scratch, shifted);
        }

        inline for (.{ "imports", "signatures", "documentation", "extras" }) |field| {
            for (@field(result.outline, field)) |span| {
                try @field(outline, field).append(scratch, .{ .start = span.start + segment.span.start, .end = span.end + segment.span.start });
            }
        }
    }

    try references.collectCaptured(&context, candidates.items, &outline);

    return .{
        .outline = try outline.freeze(storage, ts.ts_node_has_error(root) or embedded_errors),
        .references = try storage.dupe(Reference, context.references.items),
        .definitions = try storage.dupe(Definition, context.definitions.items),
    };
}

fn isDocumentation(text: []const u8) bool {
    return (std.mem.startsWith(u8, text, "///") and !std.mem.startsWith(u8, text, "////")) or
        std.mem.startsWith(u8, text, "//!") or std.mem.startsWith(u8, text, "/**") or
        std.mem.startsWith(u8, text, "/*!");
}
