const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;

pub fn resolve(c: *Context, ref: Ref) !bool {
    try @import("../../resolve/symbols.zig").resolve(c, ref, false);
    return false;
}
