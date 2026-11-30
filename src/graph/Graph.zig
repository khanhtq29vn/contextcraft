//! Borrowed dependency edges and cached outgoing degree, owned by Analysis.

const std = @import("std");
const Id = @import("../repo/File.zig").Id;

const Graph = @This();

edges: []const Edge,
out_degree: []const usize,

pub fn init(allocator: std.mem.Allocator, file_count: usize, edges: []const Edge) !Graph {
    const degree = try allocator.alloc(usize, file_count);
    @memset(degree, 0);

    for (edges) |edge| degree[edge.importer] += 1;

    return .{ .edges = edges, .out_degree = degree };
}

pub const Edge = struct {
    importer: Id,
    dependency: Id,

    pub fn lessThan(_: void, a: Edge, b: Edge) bool {
        return a.importer < b.importer or (a.importer == b.importer and a.dependency < b.dependency);
    }
};
