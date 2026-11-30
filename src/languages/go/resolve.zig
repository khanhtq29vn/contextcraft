const std = @import("std");
const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const path = @import("../../repo/path.zig");
const prefix = @import("../../resolve/text.zig").prefix;

pub const policy: @import("../../resolve/Candidates.zig").Policy = .{ .cardinality = .multiple };

pub fn resolve(c: *Context, ref: Ref) !bool {
    const name = ref.name;

    for (c.model.projects, 0..) |project, project_id| {
        if (!c.sameWorkspace(project_id)) continue;
        if (project.kind != .go or !prefix(project.name, name, '/')) continue;
        const suffix = std.mem.trimStart(u8, name[project.name.len..], "/");
        const root = if (suffix.len == 0) project.root else try path.rootPath(c.scratch, project.root, suffix) orelse continue;
        try packageFiles(c, root);
    }

    if (c.project()) |project| for (project.dependencies) |dep| {
        if (!dep.local or !prefix(dep.alias, name, '/')) continue;
        const suffix = std.mem.trimStart(u8, name[dep.alias.len..], "/");
        try packageFiles(c, if (suffix.len == 0) dep.root else try path.rootPath(c.scratch, dep.root, suffix) orelse continue);
    };

    return c.candidates.items.len == 0;
}

fn packageFiles(c: *Context, root: []const u8) !void {
    for (c.lookup.directoryFiles(.go, root)) |id| {
        if (std.mem.endsWith(u8, c.sources[id].path, "_test.go") and !std.mem.endsWith(u8, c.sources[c.importer].path, "_test.go")) continue;
        try c.add(id);
    }
}

pub fn peers(c: *Context) !void {
    try packageFiles(c, path.directory(c.sources[c.importer].path));
}
