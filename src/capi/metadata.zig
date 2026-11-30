//! Optional bulk metadata. Raw analysis is explicit and never serializes source text.

const std = @import("std");
const cc = @import("contextcraft");

pub fn analysis(allocator: std.mem.Allocator, value: *const cc.Analysis) ![]u8 {
    const File = struct { id: usize, path: []const u8, language: ?[]const u8, has_source: bool, source_bytes: usize, has_syntax_errors: bool };
    var scratch = std.heap.ArenaAllocator.init(allocator);
    defer scratch.deinit();
    const files = try scratch.allocator().alloc(File, value.files.len);

    for (value.files, files, 0..) |file, *out, id| {
        out.* = .{
            .id = id,
            .path = file.path,
            .language = if (file.language) |language| @tagName(language) else null,
            .has_source = file.source != null,
            .source_bytes = if (file.source) |source| source.len else 0,
            .has_syntax_errors = file.outline.has_syntax_errors,
        };
    }

    return std.json.Stringify.valueAlloc(allocator, .{
        .files = files,
        .edges = value.graph.edges,
        .resolutions = value.resolutions,
        .project_count = value.projects.projects.len,
    }, .{});
}

pub fn artifact(allocator: std.mem.Allocator, value: *const cc.Artifact) ![]u8 {
    return std.json.Stringify.valueAlloc(allocator, .{
        .tokens = value.tokens,
        .listing_count = value.listing_count,
        .selection = value.selection,
        .scores = value.scores,
        .findings = value.findings,
    }, .{});
}
