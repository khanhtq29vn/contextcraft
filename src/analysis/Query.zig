//! Shared immutable query and predicates. Matching scratch belongs to each parser.

const std = @import("std");
const ts = @import("tree_sitter");
const regex = @import("regex");
const node = @import("../syntax/node.zig");

const Query = @This();
const allocator = std.heap.c_allocator;

pub const Error = error{ OutOfMemory, InvalidQuery, UnsupportedQueryPredicate, QueryPredicateLimitExceeded };
const Kind = enum { equal, not_equal, any_of, not_any_of, matches, not_matches };
const Operand = union(enum) { capture: u32, literal: []const u8 };
const Predicate = struct { kind: Kind, capture: u32, operands: []const Operand, program: ?regex.Program = null };

pub const Capture = enum(u8) {
    ignore,
    imports,
    documentation,
    extra,
    header_start,
    header_end,
    header_end_inclusive,
    embedded,
    reference,
};

handle: *ts.TSQuery,
arena: std.heap.ArenaAllocator,
patterns: []const []const Predicate,
/// Byte-sized actions keep the common capture loop independent of name storage.
captures: []const Capture,
capacity: regex.program.Capacity = .{ .states = 0, .classes = 0, .dfa_states = 256 },

pub fn init(grammar: *const ts.TSLanguage, source: []const u8) Error!Query {
    var offset: u32 = 0;
    var kind: ts.TSQueryError = 0;
    const handle = ts.ts_query_new(grammar, source.ptr, @intCast(source.len), &offset, &kind) orelse return error.InvalidQuery;
    errdefer ts.ts_query_delete(handle);
    var arena = std.heap.ArenaAllocator.init(allocator);
    errdefer arena.deinit();
    const storage = arena.allocator();
    const captures = try storage.alloc(Capture, ts.ts_query_capture_count(handle));

    for (captures, 0..) |*capture, id| {
        var length: u32 = 0;
        const ptr = ts.ts_query_capture_name_for_id(handle, @intCast(id), &length);
        const name = ptr[0..length];
        const actions = std.StaticStringMap(Capture).initComptime(.{
            .{ "import", .imports },
            .{ "doc", .documentation },
            .{ "extra", .extra },
            .{ "header.start", .header_start },
            .{ "header.end", .header_end },
            .{ "header.end.inclusive", .header_end_inclusive },
            .{ "reference", .reference },
        });
        capture.* = actions.get(name) orelse if (std.mem.startsWith(u8, name, "embedded.")) .embedded else .ignore;
    }

    const patterns = try storage.alloc([]const Predicate, ts.ts_query_pattern_count(handle));
    var capacity: regex.program.Capacity = .{ .states = 0, .classes = 0, .dfa_states = 256 };

    for (patterns, 0..) |*pattern, id| {
        var length: u32 = 0;
        const ptr = ts.ts_query_predicates_for_pattern(handle, @intCast(id), &length);
        if (length == 0) {
            pattern.* = &.{};
            continue;
        }

        if (ptr == null) return error.InvalidQuery;
        const steps = ptr[0..length];
        var predicates: std.ArrayList(Predicate) = .empty;
        var start: usize = 0;

        for (steps, 0..) |step, end| {
            if (step.type != ts.TSQueryPredicateStepTypeDone) continue;
            const args = steps[start..end];
            start = end + 1;
            if (args.len < 3 or args[0].type != ts.TSQueryPredicateStepTypeString or args[1].type != ts.TSQueryPredicateStepTypeCapture) return error.UnsupportedQueryPredicate;
            const name = string(handle, args[0].value_id);
            const operation: Kind = if (std.mem.eql(u8, name, "eq?")) .equal else if (std.mem.eql(u8, name, "not-eq?")) .not_equal else if (std.mem.eql(u8, name, "any-of?")) .any_of else if (std.mem.eql(u8, name, "not-any-of?")) .not_any_of else if (std.mem.eql(u8, name, "match?")) .matches else if (std.mem.eql(u8, name, "not-match?")) .not_matches else return error.UnsupportedQueryPredicate;
            if (operation != .any_of and operation != .not_any_of and args.len != 3) return error.UnsupportedQueryPredicate;
            const operands = try storage.alloc(Operand, args.len - 2);

            for (args[2..], operands) |value, *operand| operand.* = switch (value.type) {
                ts.TSQueryPredicateStepTypeString => .{ .literal = string(handle, value.value_id) },
                ts.TSQueryPredicateStepTypeCapture => .{ .capture = value.value_id },
                else => return error.UnsupportedQueryPredicate,
            };

            var predicate: Predicate = .{ .kind = operation, .capture = args[1].value_id, .operands = operands };
            if (operation == .matches or operation == .not_matches) {
                if (operands[0] != .literal) return error.UnsupportedQueryPredicate;
                var expression = operands[0].literal;
                const insensitive = std.mem.startsWith(u8, expression, "(?i)");
                if (insensitive) expression = expression[4..];
                predicate.program = regex.Program.compile(storage, expression, .{ .bytes = true, .case_insensitive = insensitive }) catch |err| switch (err) {
                    error.OutOfMemory => return error.OutOfMemory,
                    else => return error.InvalidQuery,
                };

                var required = predicate.program.?.capacity();
                required.dfa_states = 256;
                capacity = capacity.max(required);
            }

            try predicates.append(storage, predicate);
        }

        pattern.* = try predicates.toOwnedSlice(storage);
    }

    return .{ .handle = handle, .arena = arena, .patterns = patterns, .captures = captures, .capacity = capacity };
}

pub fn deinit(self: *Query) void {
    self.arena.deinit();
    ts.ts_query_delete(self.handle);
    self.* = undefined;
}

/// Only embedded captures need their full names after query compilation.
pub fn captureName(self: *const Query, id: u32) []const u8 {
    var length: u32 = 0;
    const ptr = ts.ts_query_capture_name_for_id(self.handle, id, &length);

    return ptr[0..length];
}

pub fn allows(self: *const Query, matched: ts.TSQueryMatch, source: []const u8, scratch: ?*regex.Scratch) Error!bool {
    for (self.patterns[matched.pattern_index]) |*predicate| {
        var found = false;

        for (matched.captures[0..matched.capture_count]) |capture| {
            if (capture.index != predicate.capture) continue;
            found = true;
            const text = node.text(capture.node, source);
            var accepted = false;
            if (predicate.program) |*program| {
                accepted = (program.find(scratch orelse return error.InvalidQuery, text) catch return error.QueryPredicateLimitExceeded) != null;
            } else {
                for (predicate.operands) |operand| {
                    switch (operand) {
                        .literal => |literal| accepted = accepted or std.mem.eql(u8, text, literal),
                        .capture => |id| for (matched.captures[0..matched.capture_count]) |other| {
                            if (other.index == id) accepted = accepted or std.mem.eql(u8, text, node.text(other.node, source));
                        },
                    }
                }
            }

            if (predicate.kind == .not_equal or predicate.kind == .not_any_of or predicate.kind == .not_matches) accepted = !accepted;
            if (!accepted) return false;
        }

        if (!found) return false;
    }

    return true;
}

fn string(handle: *ts.TSQuery, id: u32) []const u8 {
    var length: u32 = 0;
    const ptr = ts.ts_query_string_value_for_id(handle, id, &length);

    return if (length == 0) "" else ptr[0..length];
}
