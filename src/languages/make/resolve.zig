const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const paths = @import("../../resolve/paths.zig");
const symbols = @import("../../resolve/symbols.zig");

pub fn resolve(c: *Context, ref: Ref) !bool {
    if (ref.mode != .target) return paths.resolve(c, ref);
    try symbols.resolve(c, ref, true);
    if (c.candidates.items.len == 0) return paths.resolve(c, ref);

    return false;
}
