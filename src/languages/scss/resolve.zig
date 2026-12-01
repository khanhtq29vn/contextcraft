const std = @import("std");
const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const path = @import("../../repo/path.zig");
const paths = @import("../../resolve/paths.zig");

pub fn resolve(c: *Context, ref: Ref) !bool {
    if (std.mem.startsWith(u8, ref.name, "sass:")) return true;

    const base = try paths.base(c, ref) orelse return false;

    if (!try c.probe(base, &.{ ".scss", ".sass", ".css" }, &.{ "_index.scss", "index.scss", "_index.sass", "index.sass" })) {
        const partial = try std.fmt.allocPrint(c.scratch, "{s}/{s}{s}", .{ path.directory(base), "_", std.fs.path.basename(base) });
        _ = try c.probe(std.mem.trimStart(u8, partial, "/"), &.{ ".scss", ".sass" }, &.{});
    }

    return false;
}
