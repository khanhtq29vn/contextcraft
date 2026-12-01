const std = @import("std");
const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const path = @import("../../repo/path.zig");

pub fn resolve(c: *Context, ref: Ref) !bool {
    // Search paths and absolute machine paths cannot identify repository files.
    if (std.mem.startsWith(u8, ref.name, "<") or std.mem.startsWith(u8, ref.name, "/")) return true;
    const base = try path.rootPath(c.scratch, path.directory(c.sources[c.importer].path), ref.name) orelse return false;
    _ = try c.probe(base, &.{}, if (ref.mode == .module) &.{"flake.nix"} else &.{"default.nix"});

    return false;
}
