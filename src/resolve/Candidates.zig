//! Candidate views borrow resolution scratch and are consumed before it is reset.

const std = @import("std");
const File = @import("../repo/File.zig");
const Graph = @import("../graph/Graph.zig");
const Context = @import("Context.zig");
const Ref = @import("../analysis/references.zig").ModuleImport;
const relative = @import("relative.zig");
const path = @import("../repo/path.zig");

const Candidates = @This();

files: []const File.Id,
cardinality: Cardinality = .unique,
missing: relative.Reason = .missing_file,

pub const Cardinality = enum { unique, multiple };

pub const Policy = struct {
    cardinality: Cardinality = .unique,
    relative_modules: bool = false,
};

pub fn collect(c: *Context, ref: Ref, external: bool, policy: Policy) !Candidates {
    var missing: relative.Reason = if (external) .external else .missing_file;
    const file_path = ref.mode == .file or ref.mode == .glob or policy.relative_modules;

    if (c.candidates.items.len == 0 and !external and file_path and std.mem.startsWith(u8, ref.name, ".")) {
        if (try path.rootPath(c.scratch, path.directory(c.sources[c.importer].path), ref.name) == null) missing = .outside_repository;
    }

    return .{
        .files = c.candidates.items,
        .cardinality = if (ref.mode == .glob or ref.mode == .namespace) .multiple else policy.cardinality,
        .missing = missing,
    };
}

pub fn apply(self: Candidates, scratch: std.mem.Allocator, resolution: *relative.Resolution, edges: *std.ArrayList(Graph.Edge)) !void {
    if (self.files.len == 0) {
        resolution.outcome = .{ .unresolved = self.missing };
        return;
    }

    const first = self.files[0];

    if (self.cardinality == .unique) {
        for (self.files[1..]) |id| {
            if (id != first) {
                resolution.outcome = .{ .unresolved = .ambiguous };
                return;
            }
        }
    }

    resolution.outcome = .{ .resolved = first };

    for (self.files) |target| try edges.append(scratch, .{ .importer = resolution.file, .dependency = target });
}
