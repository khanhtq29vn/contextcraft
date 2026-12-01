const std = @import("std");
const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const path = @import("../../repo/path.zig");
const text = @import("../../resolve/text.zig");

const prefix = text.prefix;
const replace = text.replace;
const File = @import("../../repo/File.zig");

pub const policy: @import("../../resolve/Candidates.zig").Policy = .{ .cardinality = .multiple };

pub fn resolve(c: *Context, ref: Ref) !bool {
    var module = ref.name;
    var base = path.directory(c.sources[c.importer].path);
    var relative = false;
    var source_root: []const u8 = "";
    if (c.project()) |project| for (project.source_roots) |root| {
        if (path.contains(root, base) and root.len > source_root.len) source_root = root;
    };

    while (module.len > 0 and module[0] == '.') {
        if (relative) {
            if (std.mem.eql(u8, base, source_root)) return false;
            base = path.directory(base);
        }

        relative = true;
        module = module[1..];
    }

    const converted = try replace(c.scratch, module, '.', '/');
    const roots: []const []const u8 = if (relative) &.{base} else if (c.project()) |project| project.source_roots else &.{ "", "src" };

    for (roots) |root| try pythonRoot(c, root, if (relative) source_root else root, converted, ref.members);
    if (!relative) if (c.project()) |project| for (project.dependencies) |dep| if (dep.local) {
        try pythonRoot(c, dep.root, dep.root, converted, ref.members);
        const src = try path.rootPath(c.scratch, dep.root, "src") orelse continue;
        try pythonRoot(c, src, src, converted, ref.members);
    };

    return !relative and c.candidates.items.len == 0;
}

fn pythonRoot(c: *Context, root: []const u8, source_root: []const u8, module: []const u8, members: []const []const u8) !void {
    const base = if (module.len == 0) root else try path.rootPath(c.scratch, root, module) orelse return;
    const package = try initializer(c, base);
    const target = package orelse try moduleFile(c, base);
    if (target) |id| try addModule(c, id, source_root);

    // An unresolved base may be an implicit namespace package.
    if (target != null and package == null) return;

    for (members) |member| if (!std.mem.eql(u8, member, "*")) {
        const candidate = try path.normalize(c.scratch, base, member) orelse continue;
        if (try initializer(c, candidate) orelse try moduleFile(c, candidate)) |id| try addModule(c, id, source_root);
    };
}

fn initializer(c: *Context, directory: []const u8) !?File.Id {
    if (directory.len == 0) return null;

    for ([_][]const u8{ "__init__.py", "__init__.pyw", "__init__.pyi" }) |name| {
        if (try c.pathId(directory, "/", name)) |id| return id;
    }

    return null;
}

fn moduleFile(c: *Context, base: []const u8) !?File.Id {
    if (base.len == 0) return null;

    for ([_][]const u8{ ".py", ".pyw", ".pyi" }) |extension| {
        if (try c.pathId(base, "", extension)) |id| return id;
    }

    return null;
}

fn addModule(c: *Context, id: File.Id, source_root: []const u8) !void {
    // Keep the imported module as the primary resolution target.
    try c.add(id);
    var directory = path.directory(c.sources[id].path);

    while (directory.len > source_root.len) : (directory = path.directory(directory)) {
        if (try initializer(c, directory)) |parent| try c.add(parent);
    }
}
