const std = @import("std");
const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const path = @import("../../repo/path.zig");
const text = @import("../../resolve/text.zig");

const prefix = text.prefix;
const replace = text.replace;
const capture = text.capture;
const substitute = text.substitute;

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

    for (roots) |root| try pythonRoot(c, root, converted, ref.members);
    if (!relative) if (c.project()) |project| for (project.dependencies) |dep| if (dep.local) {
        try pythonRoot(c, dep.root, converted, ref.members);
        try pythonRoot(c, try std.fmt.allocPrint(c.scratch, "{s}/src", .{dep.root}), converted, ref.members);
    };

    return !relative and c.candidates.items.len == 0;
}

fn pythonRoot(c: *Context, root: []const u8, module: []const u8, members: []const []const u8) !void {
    const base = if (module.len == 0) root else try path.rootPath(c.scratch, root, module) orelse return;
    _ = try c.probe(base, &.{ ".py", ".pyi" }, &.{ "__init__.py", "__init__.pyi" });

    for (members) |member| if (!std.mem.eql(u8, member, "*")) {
        if (try path.normalize(c.scratch, base, member)) |candidate| _ = try c.probe(candidate, &.{ ".py", ".pyi" }, &.{ "__init__.py", "__init__.pyi" });
    };
}
