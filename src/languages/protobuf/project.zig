//! Static local project metadata. Build tools are never executed.

const std = @import("std");
const r = @import("../../project/metadata.zig");
const Context = @import("../../project/DiscoveryContext.zig");

pub const supported_languages: []const @import("../registry.zig").Id = &.{.protobuf};

pub fn read(context: *Context, source: []const u8, _: []const u8) !bool {
    const storage = context.storage;
    const scratch = context.scratch;
    var project = context.project;
    const root = project.root;
    const roots = &context.roots;
    const yaml = @import("../../manifest/yaml.zig").parse(scratch, source) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => {
            project.incomplete = true;
            try roots.append(scratch, root);
            context.project = project;

            return true;
        },
    };

    for (r.array(r.get(yaml, "modules"))) |module| if (r.string(r.get(module, "path"))) |value| {
        try roots.append(scratch, try joined(storage, root, value));
    };

    if (r.get(yaml, "build")) |build| try roots.appendSlice(scratch, try r.roots(storage, root, try r.strings(scratch, r.get(build, "roots"))));
    if (roots.items.len == 0) try roots.append(scratch, root);
    context.project = project;

    return true;
}

fn joined(storage: std.mem.Allocator, root: []const u8, value: []const u8) ![]const u8 {
    return try r.path.rootPath(storage, root, value) orelse error.InvalidManifest;
}

pub fn matches(name: []const u8) bool {
    return std.mem.eql(u8, name, "buf.yaml");
}
