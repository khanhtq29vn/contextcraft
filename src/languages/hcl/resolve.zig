const std = @import("std");
const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const path = @import("../../repo/path.zig");
const paths = @import("../../resolve/paths.zig");

pub const policy: @import("../../resolve/Candidates.zig").Policy = .{ .cardinality = .multiple, .relative_modules = true };

pub fn resolve(c: *Context, ref: Ref) !bool {
    if (!std.mem.startsWith(u8, ref.name, ".")) return true;
    const base = try paths.base(c, ref) orelse return false;
    try c.files(base, .hcl, false);

    return false;
}

pub fn peers(c: *Context) !void {
    try c.files(path.directory(c.sources[c.importer].path), .hcl, false);
}
