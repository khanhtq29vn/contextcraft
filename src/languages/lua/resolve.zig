const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const path = @import("../../repo/path.zig");
const paths = @import("../../resolve/paths.zig");
const replace = @import("../../resolve/text.zig").replace;

pub fn resolve(c: *Context, ref: Ref) !bool {
    const name = ref.name;

    if (ref.mode != .module) return paths.resolve(c, ref);

    const module = try replace(c.scratch, name, '.', '/');
    const project = c.project();
    const roots: []const []const u8 = if (project) |p| p.source_roots else &.{ "", "lua", "src" };

    for (roots) |root| if (try path.normalize(c.scratch, root, module)) |base| if (try c.probe(base, &.{".lua"}, &.{"init.lua"})) return false;

    return true;
}
