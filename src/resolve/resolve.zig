//! Project-aware resolution augments literal path edges without executing tools.

const std = @import("std");
const Index = @import("../repo/Index.zig");
const Graph = @import("../graph/Graph.zig");
const File = @import("../repo/File.zig");
const Model = @import("../project/Model.zig");
const paths = @import("relative.zig");
const Candidates = @import("Candidates.zig");
const c = @import("../languages/c/resolve.zig");
pub const Options = @import("Options.zig");

pub const Result = struct {
    edges: []const Graph.Edge,
    resolutions: []const paths.Resolution,
};

/// Only final edges, resolutions, and target file lists use storage. All
/// lookup paths, search metadata, and import expansion use temporary scratch.
pub fn resolve(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, index: *const Index, model: Model, basic: paths.Result, options: Options) !Result {
    var edges: std.ArrayList(Graph.Edge) = .empty;
    try edges.appendSlice(scratch, basic.edges);
    const resolutions = try storage.dupe(paths.Resolution, basic.resolutions);
    const searches = try c.discover(scratch, sources, index, options);
    try @import("../languages/rust/resolve.zig").resolve(storage, scratch, sources, index, model, &edges, resolutions, basic.reference_offsets);

    for (resolutions) |*resolution| {
        const reference = sources[resolution.file].references[resolution.reference_index];
        var candidates: std.ArrayList(File.Id) = .empty;

        const cardinality: Candidates.Cardinality = switch (reference) {
            .c_include, .c_system_include => |value| policy: {
                if (try c.resolve(scratch, sources, index, searches, options, resolution.file, value.path, reference == .c_include)) |target| try candidates.append(scratch, target);
                break :policy .unique;
            },
            .zig_module => |value| policy: {
                const language = @import("../languages/zig/resolve.zig");
                try language.candidatesFor(scratch, model, resolution.file, value.name, &candidates);
                break :policy language.cardinality;
            },
            .swift_module => |value| policy: {
                const language = @import("../languages/swift/resolve.zig");
                try language.candidatesFor(scratch, model, sources, resolution.file, value.name, &candidates);
                break :policy language.cardinality;
            },
            else => continue,
        };

        if (candidates.items.len == 0) continue;
        const result: Candidates = .{ .files = candidates.items, .cardinality = cardinality };
        try result.apply(scratch, resolution, &edges);
    }

    try @import("imports.zig").resolve(scratch, sources, index, model, &edges, resolutions);
    try @import("../languages/swift/resolve.zig").connectPeers(scratch, model, &edges);

    std.mem.sort(Graph.Edge, edges.items, {}, Graph.Edge.lessThan);
    var count: usize = 0;

    for (edges.items) |edge| {
        if (edge.importer == edge.dependency) continue;
        if (count > 0 and std.meta.eql(edges.items[count - 1], edge)) continue;
        edges.items[count] = edge;
        count += 1;
    }

    return .{ .edges = try storage.dupe(Graph.Edge, edges.items[0..count]), .resolutions = resolutions };
}
