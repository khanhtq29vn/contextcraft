//! Node package and TypeScript configuration metadata. No configuration is executed.

const std = @import("std");
const File = @import("../../repo/File.zig");
const json = @import("../../manifest/json.zig");
const r = @import("../../project/metadata.zig");
const Model = @import("../../project/Model.zig");
const Index = @import("../../repo/Index.zig");

pub fn read(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, index: *const Index, id: usize, project: *Model.Project, mappings: *std.ArrayList(Model.Mapping), depth: usize) error{OutOfMemory}!void {
    if (depth >= 16) {
        project.incomplete = true;
        return;
    }

    const parsed = json.parse(scratch, sources[id].source orelse return) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => {
            project.incomplete = true;
            return;
        },
    };

    defer parsed.deinit();
    const root = r.path.directory(sources[id].path);
    if (r.string(r.get(parsed.value, "extends"))) |parent| {
        const normalized = try r.path.normalize(scratch, root, parent);
        const parent_id = if (normalized) |path| index.get(path) orelse index.get(try std.fmt.allocPrint(scratch, "{s}.json", .{path})) else null;
        if (parent_id) |next| try read(storage, scratch, sources, index, next, project, mappings, depth + 1) else project.incomplete = true;
    }

    const options = r.get(parsed.value, "compilerOptions") orelse return;
    const base = if (r.string(r.get(options, "baseUrl"))) |value| try r.path.rootPath(storage, root, value) orelse root else if (project.source_roots.len > 0) project.source_roots[0] else root;
    project.source_roots = try storage.dupe([]const u8, &.{base});
    if (r.get(options, "paths")) |paths| if (paths == .object) {
        mappings.clearRetainingCapacity();
        var iterator = paths.object.iterator();

        while (iterator.next()) |entry| {
            const targets = try r.roots(storage, base, try r.strings(scratch, entry.value_ptr.*));
            try mappings.append(storage, .{ .pattern = try r.copy(storage, entry.key_ptr.*), .targets = targets });
        }
    };

    project.includes = try r.strings(storage, r.get(parsed.value, "include"));
    project.excludes = try r.strings(storage, r.get(parsed.value, "exclude"));
}
