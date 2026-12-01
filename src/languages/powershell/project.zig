//! Module manifests establish local PowerShell source roots.

const std = @import("std");
const Context = @import("../../project/DiscoveryContext.zig");

pub const supported_languages: []const @import("../registry.zig").Id = &.{.powershell};

pub fn matches(name: []const u8) bool {
    return std.mem.endsWith(u8, name, ".psd1");
}

pub fn read(c: *Context, _: []const u8, name: []const u8) !bool {
    // Plain data dictionaries are not module projects. Recognized module entries
    // have already been extracted by the syntax pass.
    const file = c.sources[c.project.manifest];
    if (file.references.len == 0) return false;
    c.project.name = try c.storage.dupe(u8, name[0 .. name.len - 5]);
    try c.roots.append(c.scratch, c.project.root);

    return true;
}
