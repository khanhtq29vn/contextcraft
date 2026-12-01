const std = @import("std");
const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const paths = @import("../../resolve/paths.zig");

pub const policy: @import("../../resolve/Candidates.zig").Policy = .{ .cardinality = .multiple };

pub fn resolve(c: *Context, ref: Ref) !bool {
    const name = ref.name;

    if (ref.mode != .module) return paths.resolve(c, ref);

    for (c.model.projects) |project| if (project.kind == .r and std.mem.eql(u8, project.name, name)) {
        for (project.source_roots) |root| try c.files(root, .r, true);
    };

    return c.candidates.items.len == 0;
}
