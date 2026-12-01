//! Nearest compatible project ownership, using borrowed directory prefixes.

const std = @import("std");
const File = @import("../repo/File.zig");
const Model = @import("Model.zig");
const paths = @import("../repo/path.zig");

pub fn assign(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, projects: []const Model.Project) ![]const ?usize {
    const owners = try storage.alloc(?usize, sources.len);
    @memset(owners, null);
    if (projects.len == 0) return owners;

    var roots: std.StringHashMapUnmanaged(std.ArrayList(usize)) = .empty;

    for (projects, 0..) |project, id| {
        const entry = try roots.getOrPut(scratch, project.root);
        if (!entry.found_existing) entry.value_ptr.* = .empty;
        try entry.value_ptr.append(scratch, id);
    }

    for (sources, owners) |file, *owner| {
        if (file.language == null) continue;
        var directory = file.path;

        while (true) {
            if (roots.get(directory)) |candidates| for (candidates.items) |id| {
                if (!@import("../languages/projects.zig").compatible(projects[id].kind, file.language)) continue;
                owner.* = id;
                break;
            };

            if (owner.* != null or directory.len == 0) break;
            directory = paths.directory(directory);
        }
    }

    return owners;
}
