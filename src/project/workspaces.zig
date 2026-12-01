//! Explicit local workspace membership, shared by manifest providers.

const std = @import("std");
const Model = @import("Model.zig");
const File = @import("../repo/File.zig");
const path = @import("../repo/path.zig");
const glob = @import("../repo/glob.zig").matches;

pub fn discover(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, projects: []const Model.Project, cargo: []const Model.Workspace) ![]const Model.Workspace {
    var result: std.ArrayList(Model.Workspace) = .empty;
    try result.appendSlice(storage, cargo);

    for (projects, 0..) |project, project_id| {
        if (project.workspace_patterns.len == 0) continue;
        var members: std.ArrayList(usize) = .empty;
        try members.append(storage, project_id);

        for (projects, 0..) |candidate, id| {
            if (candidate.kind != project.kind or id == project_id) continue;
            var included = false;

            for (project.workspace_patterns) |pattern| {
                const negative = std.mem.startsWith(u8, pattern, "!");
                const normalized = try path.rootPath(scratch, project.root, if (negative) pattern[1..] else pattern) orelse continue;
                if (glob(normalized, candidate.root)) included = !negative;
            }

            if (included) try members.append(storage, id);
        }

        try result.append(storage, .{ .root = project.root, .members = try members.toOwnedSlice(storage) });
    }

    try result.appendSlice(storage, try @import("../languages/go/workspace.zig").discover(storage, scratch, sources, projects));

    try result.appendSlice(storage, try @import("../languages/swift/xcode.zig").workspaces(storage, scratch, sources, projects));
    return result.toOwnedSlice(storage);
}
