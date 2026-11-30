//! Literal path resolution only. Ecosystem resolvers can consume the remaining
//! typed references when project metadata is available.

const std = @import("std");
const Index = @import("../repo/Index.zig");
const Graph = @import("../graph/Graph.zig");
const File = @import("../repo/File.zig");

pub const Reason = enum {
    missing_file,
    outside_repository,
    project_metadata_required,
    dynamic,
    ambiguous,
    external,
};

pub const Resolution = struct {
    file: File.Id,
    reference_index: usize,
    outcome: union(enum) {
        resolved: File.Id,
        unresolved: Reason,
    },
};

pub const Result = struct {
    edges: []const Graph.Edge,
    resolutions: []const Resolution,
    reference_offsets: []const usize,
};

const repo_path = @import("../repo/path.zig");

/// Storage must be an arena. Scratch can be discarded when this call returns.
pub fn resolve(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, index: *const Index) !Result {
    const offsets = try storage.alloc(usize, sources.len + 1);
    var edges: std.ArrayList(Graph.Edge) = .empty;
    var resolutions: std.ArrayList(Resolution) = .empty;

    for (sources, 0..) |source, id| {
        offsets[id] = resolutions.items.len;
        const directory = if (std.mem.lastIndexOfScalar(u8, source.path, '/')) |slash| source.path[0..slash] else "";

        for (source.references, 0..) |reference, reference_index| {
            const outcome: @FieldType(Resolution, "outcome") = outcome: {
                const path = switch (reference) {
                    .relative_file, .c_include => |value| value.path,
                    .dynamic => break :outcome .{ .unresolved = .dynamic },
                    else => break :outcome .{ .unresolved = .project_metadata_required },
                };

                const normalized = try repo_path.normalize(scratch, directory, path) orelse
                    break :outcome .{ .unresolved = .outside_repository };
                const target = index.get(normalized) orelse
                    break :outcome .{ .unresolved = .missing_file };

                if (target != id) try edges.append(scratch, .{ .importer = id, .dependency = target });
                break :outcome .{ .resolved = target };
            };

            try resolutions.append(scratch, .{ .file = id, .reference_index = reference_index, .outcome = outcome });
        }
    }

    offsets[sources.len] = resolutions.items.len;
    std.mem.sort(Graph.Edge, edges.items, {}, Graph.Edge.lessThan);
    var count: usize = 0;

    for (edges.items) |edge| {
        if (count > 0 and std.meta.eql(edges.items[count - 1], edge)) continue;
        edges.items[count] = edge;
        count += 1;
    }

    return .{
        .edges = try storage.dupe(Graph.Edge, edges.items[0..count]),
        .resolutions = try storage.dupe(Resolution, resolutions.items),
        .reference_offsets = offsets,
    };
}
