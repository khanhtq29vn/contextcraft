//! Static source-root metadata.

const std = @import("std");
const Context = @import("../../project/DiscoveryContext.zig");

pub const supported_languages: []const @import("../registry.zig").Id = &.{.hcl};

pub fn read(context: *Context, _: []const u8, _: []const u8) !bool {
    try context.roots.append(context.scratch, context.project.root);

    return true;
}

pub fn matches(name: []const u8) bool {
    return std.mem.endsWith(u8, name, ".tf");
}

/// A Terraform directory is one project even when it contains multiple .tf files.
pub const unique_root = true;
