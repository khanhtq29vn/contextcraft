const std = @import("std");
const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const path = @import("../../repo/path.zig");

pub fn resolve(c: *Context, ref: Ref) !bool {
    if (std.mem.startsWith(u8, ref.name, "/") or std.mem.indexOfScalar(u8, ref.name, ':') != null) return true;
    const base = try path.rootPath(c.scratch, path.directory(c.sources[c.importer].path), ref.name) orelse return false;
    if (try c.probe(base, &.{ ".psd1", ".psm1", ".ps1" }, &.{})) return false;
    if (ref.mode == .file or std.mem.indexOfScalar(u8, ref.name, '/') != null or std.fs.path.extension(ref.name).len > 0) return false;
    const filename = try std.fmt.allocPrint(c.scratch, "{s}.psd1", .{ref.name});
    const module = try std.fmt.allocPrint(c.scratch, "{s}.psm1", .{ref.name});
    if (try c.probe(base, &.{}, &.{ filename, module })) return false;

    return true;
}
