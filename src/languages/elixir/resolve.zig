const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const symbols = @import("../../resolve/symbols.zig");

pub fn resolve(c: *Context, ref: Ref) !bool {
    try symbols.resolve(c, ref, false);

    return false;
}
