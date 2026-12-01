//! Static local project metadata. Build tools are never executed.

const std = @import("std");
const r = @import("../../project/metadata.zig");
const Context = @import("../../project/DiscoveryContext.zig");

pub const supported_languages: []const @import("../registry.zig").Id = &.{.r};

pub fn read(context: *Context, source: []const u8, _: []const u8) !bool {
    const storage = context.storage;
    const scratch = context.scratch;
    var project = context.project;
    const root = project.root;
    const roots = &context.roots;
    try roots.append(scratch, try joined(storage, root, "R"));
    var lines = std.mem.tokenizeAny(u8, source, "\r\n");

    while (lines.next()) |line| if (std.mem.startsWith(u8, line, "Package:")) {
        project.name = try r.copy(storage, std.mem.trim(u8, line[8..], " \t"));
    };

    context.project = project;

    return true;
}

fn joined(storage: std.mem.Allocator, root: []const u8, value: []const u8) ![]const u8 {
    return try r.path.rootPath(storage, root, value) orelse error.InvalidManifest;
}

pub fn matches(name: []const u8) bool {
    return std.mem.eql(u8, name, "DESCRIPTION");
}
