//! Resolve typed references and aggregate deterministic candidate outcomes.

const std = @import("std");
const Context = @import("Context.zig");
const File = @import("../repo/File.zig");
const Index = @import("../repo/Index.zig");
const Model = @import("../project/Model.zig");
const Lookup = @import("Lookup.zig");
const Resolution = @import("relative.zig").Resolution;
const Graph = @import("../graph/Graph.zig");
const languages = @import("../languages/resolve.zig");
const Candidates = @import("Candidates.zig");

pub fn resolve(scratch: std.mem.Allocator, sources: []const File, index: *const Index, model: Model, edges: *std.ArrayList(Graph.Edge), resolutions: []Resolution) !void {
    var needed = false;

    for (resolutions) |resolution| {
        const reference = sources[resolution.file].references[resolution.reference_index];
        if (reference == .module or reference == .docker_copy) {
            needed = true;
            break;
        }
    }

    if (!needed) for (sources) |file| {
        if (languages.hasPeers(file.language orelse continue)) {
            needed = true;
            break;
        }
    };

    if (!needed) return;

    const lookup = try Lookup.init(scratch, sources);
    const seen = try scratch.alloc(bool, sources.len);
    @memset(seen, false);
    var candidates: std.ArrayList(File.Id) = .empty;
    var path_buffer: std.ArrayList(u8) = .empty;

    for (resolutions) |*resolution| {
        const reference = sources[resolution.file].references[resolution.reference_index];
        if (reference != .module and reference != .docker_copy) continue;
        var c: Context = .{ .scratch = scratch, .sources = sources, .index = index, .model = model, .importer = resolution.file, .lookup = &lookup, .candidates = &candidates, .path_buffer = &path_buffer, .seen = seen };
        c.reset();
        const result: Candidates = switch (reference) {
            .module => |ref| try languages.resolve(&c, ref),
            .docker_copy => |copy| result: {
                const missing = try @import("../languages/dockerfile/resolve.zig").resolve(&c, copy);
                break :result .{ .files = candidates.items, .cardinality = .multiple, .missing = missing };
            },
            else => unreachable,
        };
        try result.apply(scratch, resolution, edges);
    }

    // Language resolvers can contribute implicit compilation-unit dependencies.
    for (sources, 0..) |file, id| {
        const language = file.language orelse continue;
        if (!languages.hasPeers(language)) continue;
        var c: Context = .{ .scratch = scratch, .sources = sources, .index = index, .model = model, .importer = id, .lookup = &lookup, .candidates = &candidates, .path_buffer = &path_buffer, .seen = seen };
        c.reset();

        try languages.peers(&c);

        for (c.candidates.items) |target| try edges.append(scratch, .{ .importer = id, .dependency = target });
    }
}
