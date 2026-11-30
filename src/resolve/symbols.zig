const std = @import("std");
const Context = @import("Context.zig");
const Ref = @import("../analysis/references.zig").ModuleImport;
const path = @import("../repo/path.zig");

pub fn resolve(c: *Context, ref: Ref, local_only: bool) !void {
    const name = ref.name;
    const values = c.lookup.symbolFiles(ref.kind, name, ref.mode == .namespace) orelse c.lookup.symbolFiles(ref.kind, name, false);
    if (values) |list| for (list) |id| {
        if (!c.visible(id)) continue;
        if (local_only and id != c.importer and !try directImport(c, id)) continue;
        try c.add(id);
    };
}

fn directImport(c: *Context, id: usize) !bool {
    const directory = path.directory(c.sources[c.importer].path);

    for (c.sources[c.importer].references) |reference| if (reference == .module and reference.module.mode == .file) {
        const candidate = try path.normalize(c.scratch, directory, reference.module.name);
        if (candidate) |value| if (std.mem.eql(u8, value, c.sources[id].path)) return true;
    };

    return false;
}
