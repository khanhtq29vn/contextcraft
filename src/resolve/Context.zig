//! Scratch-only resolution state. Candidate IDs are copied into the final graph.

const std = @import("std");
const File = @import("../repo/File.zig");
const Index = @import("../repo/Index.zig");
const Model = @import("../project/Model.zig");
const Lookup = @import("Lookup.zig");
const path = @import("../repo/path.zig");
const glob = @import("../repo/glob.zig").matches;

scratch: std.mem.Allocator,
sources: []const File,
index: *const Index,
model: Model,
importer: usize,
lookup: *const Lookup,

/// Reused across sequential references. No scratch buffers escape resolution.
candidates: *std.ArrayList(File.Id),
path_buffer: *std.ArrayList(u8),
seen: []bool,

pub fn add(c: *@This(), id: usize) !void {
    if (c.seen[id]) return;
    try c.candidates.append(c.scratch, id);
    c.seen[id] = true;
}

pub fn reset(c: *@This()) void {
    for (c.candidates.items) |id| c.seen[id] = false;
    c.candidates.clearRetainingCapacity();
}

pub fn exact(c: *@This(), candidate: []const u8) !bool {
    if (c.index.get(candidate)) |id| {
        try c.add(id);

        return true;
    }

    return false;
}

pub fn probe(c: *@This(), base: []const u8, extensions: []const []const u8, directory: []const []const u8) !bool {
    if (try c.exact(base)) return true;

    for (extensions) |extension| {
        if (try c.probePath(base, "", extension)) return true;
    }

    for (directory) |entry| {
        if (try c.probePath(base, "/", entry)) return true;
    }

    return false;
}

fn probePath(c: *@This(), base: []const u8, separator: []const u8, suffix: []const u8) !bool {
    const id = try c.pathId(base, separator, suffix) orelse return false;
    try c.add(id);

    return true;
}

/// Reuses the path buffer for an immediate lookup without adding a candidate.
pub fn pathId(c: *@This(), base: []const u8, separator: []const u8, suffix: []const u8) !?File.Id {
    c.path_buffer.clearRetainingCapacity();
    try c.path_buffer.appendSlice(c.scratch, base);
    try c.path_buffer.appendSlice(c.scratch, separator);
    try c.path_buffer.appendSlice(c.scratch, suffix);

    return c.index.get(c.path_buffer.items);
}

pub fn projectRoot(c: *@This()) []const u8 {
    return if (c.model.owners[c.importer]) |id| c.model.projects[id].root else "";
}

pub fn project(c: *@This()) ?Model.Project {
    return if (c.model.owners[c.importer]) |id| c.model.projects[id] else null;
}

pub fn files(c: *@This(), root: []const u8, language: ?@import("../languages/registry.zig").Id, recursive: bool) !void {
    if (!recursive) {
        const id = language orelse return;

        for (c.lookup.directoryFiles(id, root)) |target| {
            try c.add(target);
        }

        return;
    }

    for (c.sources, 0..) |file, id| {
        if (!path.contains(root, file.path) or file.language != language) continue;

        try c.add(id);
    }
}

pub fn sameWorkspace(c: *@This(), project_id: usize) bool {
    const own_id = c.model.owners[c.importer] orelse return false;
    if (project_id == own_id) return true;

    for (c.model.workspaces) |workspace| {
        if (std.mem.indexOfScalar(usize, workspace.members, own_id) != null and std.mem.indexOfScalar(usize, workspace.members, project_id) != null) return true;
    }

    return false;
}

pub fn visible(c: *@This(), id: usize) bool {
    const own = c.project() orelse return true;
    if (c.model.owners[id]) |owner| if (c.model.projects[owner].kind == own.kind and std.mem.eql(u8, c.model.projects[owner].root, own.root)) return true;

    for (own.dependencies) |dep| if (dep.local and (path.contains(dep.root, c.sources[id].path) or glob(dep.root, path.directory(c.sources[id].path)))) return true;
    if (c.model.owners[c.importer]) |own_id| for (c.model.workspaces) |workspace| {
        if (std.mem.indexOfScalar(usize, workspace.members, own_id) == null) continue;
        const candidate_owner = c.model.owners[id] orelse continue;
        if (std.mem.indexOfScalar(usize, workspace.members, candidate_owner) == null) continue;

        for (own.dependencies) |dep| if (std.mem.eql(u8, dep.alias, c.model.projects[candidate_owner].name)) return true;
    };

    return false;
}
