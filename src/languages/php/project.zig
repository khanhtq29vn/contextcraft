//! Static local project metadata. Build tools are never executed.

const std = @import("std");
const json = @import("../../manifest/json.zig");
const r = @import("../../project/metadata.zig");
const Model = @import("../../project/Model.zig");
const Context = @import("../../project/DiscoveryContext.zig");

pub const supported_languages: []const @import("../registry.zig").Id = &.{.php};

pub fn read(context: *Context, source: []const u8, _: []const u8) !bool {
    const storage = context.storage;
    const scratch = context.scratch;
    var project = context.project;
    const root = project.root;
    const roots = &context.roots;
    const dependencies = &context.dependencies;
    const doc = json.parse(scratch, source) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return false,
    };

    defer doc.deinit();
    project.name = try r.copy(storage, r.string(r.get(doc.value, "name")) orelse project.name);
    var mappings: std.ArrayList(Model.Mapping) = .empty;

    for ([_][]const u8{ "autoload", "autoload-dev" }) |section| {
        const autoload = r.get(doc.value, section) orelse continue;

        for ([_][]const u8{ "psr-4", "psr-0" }) |key| {
            const object = r.get(autoload, key) orelse continue;
            if (object != .object) continue;
            var iterator = object.object.iterator();

            while (iterator.next()) |entry| try mappings.append(storage, .{ .pattern = try r.copy(storage, entry.key_ptr.*), .targets = try r.roots(storage, root, try r.strings(scratch, entry.value_ptr.*)) });
        }

        try roots.appendSlice(scratch, try r.roots(storage, root, try r.strings(scratch, r.get(autoload, "classmap"))));
    }

    project.mappings = try mappings.toOwnedSlice(storage);

    for (r.array(r.get(doc.value, "repositories"))) |repository| {
        if (!std.mem.eql(u8, r.string(r.get(repository, "type")) orelse "", "path")) continue;
        if (r.string(r.get(repository, "url"))) |value| try dependencies.append(storage, .{ .alias = "", .root = try joined(storage, root, value) });
    }

    context.project = project;

    return true;
}

fn joined(storage: std.mem.Allocator, root: []const u8, value: []const u8) ![]const u8 {
    return try r.path.rootPath(storage, root, value) orelse error.InvalidManifest;
}

pub fn matches(name: []const u8) bool {
    return std.mem.eql(u8, name, "composer.json");
}
