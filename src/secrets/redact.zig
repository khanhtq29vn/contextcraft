//! Builds an output-only view. Original analysis, dependency graph, and byte spans
//! remain untouched. Remapped outlines cannot expose a partial matched secret.

const std = @import("std");
const File = @import("../repo/File.zig");
const Outline = @import("../analysis/Outline.zig");
const Finding = @import("Finding.zig");

pub const marker = "[REDACTED]";

/// Storage must be an arena. The view borrows unchanged bytes from Analysis.
pub fn prepare(storage: std.mem.Allocator, sources: []const File, findings: []const Finding) ![]const File {
    if (findings.len == 0) return sources;
    const files = try storage.dupe(File, sources);
    var next: usize = 0;

    for (files, 0..) |*file, id| {
        const first = next;

        while (next < findings.len and findings[next].file == id) next += 1;
        const matches = findings[first..next];
        if (matches.len == 0) continue;
        file.path = try text(storage, file.path, matches, .path);
        const source = file.source orelse continue;
        var hidden = false;

        for (matches) |finding| hidden = hidden or finding.rule == .sensitive_file;
        if (hidden) {
            file.source = null;
            file.outline = .{};
            file.references = &.{};
            file.definitions = &.{};
            continue;
        }

        var source_count: usize = 0;

        while (source_count < matches.len and matches[source_count].location == .source) source_count += 1;
        if (source_count == 0) continue;
        file.source = try text(storage, source, matches, .source);
        const edits = try Edits.init(storage, matches[0..source_count]);
        file.outline = .{
            .imports = try remap(storage, source, file.outline.imports, edits),
            .signatures = try remap(storage, source, file.outline.signatures, edits),
            .documentation = try remap(storage, source, file.outline.documentation, edits),
            .extras = try remap(storage, source, file.outline.extras, edits),
            .has_syntax_errors = file.outline.has_syntax_errors,
        };
    }

    return files;
}

fn text(storage: std.mem.Allocator, source: []const u8, findings: []const Finding, location: Finding.Location) ![]const u8 {
    var output: std.ArrayList(u8) = .empty;
    var cursor: usize = 0;
    var matched = false;

    for (findings) |finding| {
        if (finding.location != location) continue;
        const span = finding.span;
        if (!span.valid(source) or span.start < cursor) return error.InvalidSecretSpan;
        try output.appendSlice(storage, source[cursor..span.start]);
        try output.appendSlice(storage, marker);
        cursor = span.end;
        matched = true;
    }

    if (!matched) return source;
    try output.appendSlice(storage, source[cursor..]);

    return output.toOwnedSlice(storage);
}

fn remap(storage: std.mem.Allocator, source: []const u8, spans: []const Outline.Span, edits: Edits) ![]const Outline.Span {
    const result = try storage.alloc(Outline.Span, spans.len);

    for (spans, result) |span, *mapped| {
        if (!span.valid(source)) return error.InvalidSpan;
        mapped.* = .{ .start = edits.offset(span.start, false), .end = edits.offset(span.end, true) };
    }

    return result;
}

// Precompute replacement ends once per file. Each range boundary then costs
// O(log findings), including nested outlines whose end offsets are not sorted.
const Edits = struct {
    findings: []const Finding,
    replacement_ends: []const usize,

    fn init(storage: std.mem.Allocator, findings: []const Finding) !Edits {
        const ends = try storage.alloc(usize, findings.len);
        var old_cursor: usize = 0;
        var new_cursor: usize = 0;

        for (findings, ends) |finding, *end| {
            new_cursor += finding.span.start - old_cursor + marker.len;
            end.* = new_cursor;
            old_cursor = finding.span.end;
        }

        return .{ .findings = findings, .replacement_ends = ends };
    }

    fn offset(self: Edits, original: usize, end_boundary: bool) usize {
        var low: usize = 0;
        var high = self.findings.len;

        while (low < high) {
            const middle = low + (high - low) / 2;
            if (self.findings[middle].span.end <= original) low = middle + 1 else high = middle;
        }

        const old_cursor = if (low == 0) 0 else self.findings[low - 1].span.end;
        const new_cursor = if (low == 0) 0 else self.replacement_ends[low - 1];
        if (low < self.findings.len) {
            const start = self.findings[low].span.start;
            if (original > start) return new_cursor + start - old_cursor + (if (end_boundary) marker.len else @as(usize, 0));
        }

        return new_cursor + original - old_cursor;
    }
};
