const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const paths = @import("../../resolve/paths.zig");

pub fn resolve(c: *Context, ref: Ref) !bool {
    if (ref.mode != .module) return paths.resolve(c, ref);
    const base = try paths.base(c, ref) orelse return false;
    _ = try c.probe(base, &.{}, &.{ "action.yml", "action.yaml", "Dockerfile" });
    return false;
}
