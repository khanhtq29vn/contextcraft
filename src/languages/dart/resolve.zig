const std = @import("std");
const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const paths = @import("../../resolve/paths.zig");
const path = @import("../../repo/path.zig");

pub fn resolve(c: *Context, ref: Ref) !bool {
    if (ref.mode == .file) return paths.resolve(c, ref);
    if (!std.mem.startsWith(u8, ref.name, "package:")) return true;
    const name = ref.name[8..];
    const slash = std.mem.indexOfScalar(u8, name, '/') orelse return true;
    const package = name[0..slash];
    const member = try @import("../../resolve/text.zig").decodePath(c.scratch, name[slash + 1 ..]) orelse return false;
    const own = c.project() orelse return true;
    var root: ?[]const u8 = null;

    if (std.mem.eql(u8, own.name, package)) {
        root = own.root;
    } else {
        for (own.dependencies) |dep| {
            if (!std.mem.eql(u8, dep.alias, package)) continue;
            if (dep.local) {
                root = dep.root;
            } else for (c.model.projects, 0..) |candidate, id| {
                if (candidate.kind == .dart and std.mem.eql(u8, candidate.name, package) and c.sameWorkspace(id)) root = candidate.root;
            }
        }
    }

    const package_root = root orelse return true;
    const lib = try path.rootPath(c.scratch, package_root, "lib") orelse return false;
    const target = try path.rootPath(c.scratch, lib, member) orelse return false;
    if (!path.contains(lib, target)) return false;
    _ = try c.exact(target);

    return false;
}
