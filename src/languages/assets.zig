//! File assets shared by markup and container-copy extraction.

const std = @import("std");
const Context = @import("../resolve/Context.zig");
const Ref = @import("../analysis/references.zig").ModuleImport;
const paths = @import("../resolve/paths.zig");
const path = @import("../repo/path.zig");
const Pattern = @import("../repo/PathPattern.zig");

pub fn resolve(c: *Context, ref: Ref) !bool {
    if (ref.mode != .glob) return paths.resolve(c, ref);
    const candidate = try paths.base(c, ref) orelse return false;
    const pattern = try Pattern.init(c.scratch, candidate);
    const directory = path.directory(c.sources[c.importer].path);

    for (c.sources, 0..) |file, id| {
        if (!pattern.matchesAncestor(file.path)) continue;
        const relative = if (directory.len > 0 and file.path.len > directory.len and path.contains(directory, file.path))
            file.path[directory.len + 1 ..]
        else
            file.path;
        if (!ref.include_hidden and hidden(relative)) continue;
        try c.add(id);
    }

    return false;
}

fn hidden(relative: []const u8) bool {
    var components = std.mem.splitScalar(u8, relative, '/');

    while (components.next()) |component| {
        if (component.len > 0 and (component[0] == '.' or component[0] == '_')) return true;
    }

    return false;
}
