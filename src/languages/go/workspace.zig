//! Literal go.work use directives. Paths are resolved within the snapshot.

const std = @import("std");
const Model = @import("../../project/Model.zig");
const File = @import("../../repo/File.zig");
const path = @import("../../repo/path.zig");

pub fn discover(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, projects: []const Model.Project) ![]const Model.Workspace {
    var result: std.ArrayList(Model.Workspace) = .empty;

    for (sources) |file| {
        if (!std.mem.eql(u8, std.fs.path.basename(file.path), "go.work")) continue;
        var members: std.ArrayList(usize) = .empty;
        var lines = std.mem.splitScalar(u8, file.source orelse continue, '\n');
        var block = false;

        while (lines.next()) |line| {
            var words = std.mem.tokenizeAny(u8, line, " \t\r\"");
            const first = words.next() orelse continue;
            if (std.mem.eql(u8, first, "use")) {
                const value = words.next() orelse continue;
                if (std.mem.eql(u8, value, "(")) {
                    block = true;
                    continue;
                }

                try addGo(storage, scratch, projects, path.directory(file.path), value, &members);
            } else if (std.mem.eql(u8, first, ")")) block = false else if (block and !std.mem.startsWith(u8, first, "//")) try addGo(storage, scratch, projects, path.directory(file.path), first, &members);
        }

        try result.append(storage, .{ .root = path.directory(file.path), .members = try members.toOwnedSlice(storage) });
    }

    return result.toOwnedSlice(storage);
}

fn addGo(storage: std.mem.Allocator, scratch: std.mem.Allocator, projects: []const Model.Project, root: []const u8, value: []const u8, members: *std.ArrayList(usize)) !void {
    const target = try path.rootPath(scratch, root, value) orelse return;

    for (projects, 0..) |project, id| if (project.kind == .go and std.mem.eql(u8, project.root, target) and std.mem.indexOfScalar(usize, members.items, id) == null) {
        try members.append(storage, id);
    };
}
