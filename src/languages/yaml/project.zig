//! Static source-root metadata.

const std = @import("std");
const Context = @import("../../project/DiscoveryContext.zig");

pub const supported_languages: []const @import("../registry.zig").Id = &.{ .yaml, .json };

pub fn read(context: *Context, _: []const u8, _: []const u8) !bool {
    try context.roots.append(context.scratch, context.project.root);

    return true;
}

pub fn matches(name: []const u8) bool {
    return std.mem.eql(u8, name, "kustomization.yaml");
}
