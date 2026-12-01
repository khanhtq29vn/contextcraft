//! Static local project metadata. Build tools are never executed.

const std = @import("std");
const r = @import("../../project/metadata.zig");
const Context = @import("../../project/DiscoveryContext.zig");

pub const supported_languages: []const @import("../registry.zig").Id = &.{.go};

pub fn read(context: *Context, source: []const u8, _: []const u8) !bool {
    const storage = context.storage;
    const scratch = context.scratch;
    var project = context.project;
    const root = project.root;
    const roots = &context.roots;
    const dependencies = &context.dependencies;
    var lines = std.mem.tokenizeAny(u8, source, "\r\n");
    var replacement_block = false;

    while (lines.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \t");
        if (std.mem.startsWith(u8, trimmed, "//")) continue;
        var words = std.mem.tokenizeAny(u8, trimmed, " \t\"");
        const first = words.next() orelse continue;
        if (std.mem.eql(u8, first, "module")) {
            project.name = try r.copy(storage, words.next() orelse project.name);
            project.module_name = project.name;
        }

        if (std.mem.eql(u8, first, "replace") and std.mem.indexOfScalar(u8, trimmed, '(') != null) {
            replacement_block = true;
            continue;
        }

        if (std.mem.eql(u8, first, ")")) {
            replacement_block = false;
            continue;
        }

        if (std.mem.eql(u8, first, "replace") or replacement_block) {
            const alias = if (replacement_block) first else words.next() orelse continue;
            const arrow = std.mem.indexOf(u8, trimmed, "=>") orelse continue;
            var targets = std.mem.tokenizeAny(u8, trimmed[arrow + 2 ..], " \t\"");
            const target = targets.next() orelse continue;
            if (std.mem.startsWith(u8, target, ".")) try dependencies.append(storage, .{ .alias = try r.copy(storage, alias), .root = try joined(storage, root, target) });
        }
    }

    try roots.append(scratch, root);
    context.project = project;

    return true;
}

fn joined(storage: std.mem.Allocator, root: []const u8, value: []const u8) ![]const u8 {
    return try r.path.rootPath(storage, root, value) orelse error.InvalidManifest;
}

pub fn matches(name: []const u8) bool {
    return std.mem.eql(u8, name, "go.mod");
}
