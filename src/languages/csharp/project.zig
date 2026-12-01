//! Static local project metadata. Build tools are never executed.

const std = @import("std");
const r = @import("../../project/metadata.zig");
const Context = @import("../../project/DiscoveryContext.zig");
const xmlValue = @import("../../manifest/xml.zig").value;

pub const supported_languages: []const @import("../registry.zig").Id = &.{.csharp};

pub fn read(context: *Context, source: []const u8, _: []const u8) !bool {
    const storage = context.storage;
    const scratch = context.scratch;
    var project = context.project;
    const root = project.root;
    const roots = &context.roots;
    const dependencies = &context.dependencies;
    const defaults: []const []const u8 = &.{"."};
    try roots.appendSlice(scratch, try r.roots(storage, root, defaults));
    if (xmlValue(source, "AssemblyName")) |value| project.name = try r.copy(storage, value);
    if (xmlValue(source, "sourceDirectory")) |value| if (std.mem.indexOfScalar(u8, value, '$') == null) {
        try roots.append(scratch, try joined(storage, root, value));
    };

    var tags: @import("../../manifest/xml.zig").Tags = .{ .source = source };
    var active: std.ArrayList(bool) = .empty;
    while (tags.next()) |tag| {
        if (tag.closing) {
            if (active.items.len > 0) active.items.len -= 1;
            continue;
        }
        var enabled = if (active.items.len > 0) active.items[active.items.len - 1] else true;
        if (tag.attribute("Condition")) |condition| {
            if (std.ascii.eqlIgnoreCase(std.mem.trim(u8, condition, " \t\r\n\"'"), "false")) enabled = false;
        }
        if (!tag.empty) try active.append(scratch, enabled);
        if (!enabled or !std.mem.eql(u8, tag.name, "ProjectReference")) continue;
        const include = tag.attribute("Include") orelse continue;
        if (std.mem.indexOfAny(u8, include, "$&\x00") != null) continue;
        const path = try scratch.dupe(u8, include);
        std.mem.replaceScalar(u8, path, '\\', '/');
        const target = try r.path.normalize(storage, root, path) orelse continue;
        try dependencies.append(storage, .{ .alias = std.fs.path.basename(r.path.directory(target)), .root = r.path.directory(target) });
    }

    context.project = project;

    return true;
}

fn joined(storage: std.mem.Allocator, root: []const u8, value: []const u8) ![]const u8 {
    return try r.path.rootPath(storage, root, value) orelse error.InvalidManifest;
}

pub fn matches(name: []const u8) bool {
    return std.mem.endsWith(u8, name, ".csproj");
}
