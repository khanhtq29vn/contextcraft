const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const path = @import("../../repo/path.zig");
const paths = @import("../../resolve/paths.zig");

pub fn resolve(c: *Context, ref: Ref) !bool {
    const base = try paths.base(c, ref) orelse return false;
    const value = try @import("../../resolve/text.zig").decodePath(c.scratch, ref.name) orelse return false;

    if (!try c.exact(base)) {
        if (c.project()) |project| for (project.source_roots) |root| {
            const candidate = try path.normalize(c.scratch, root, value) orelse continue;
            if (try c.exact(candidate)) return false;
        };

        if (try path.normalize(c.scratch, c.projectRoot(), value)) |candidate| _ = try c.exact(candidate);
    }

    return false;
}
