const std = @import("std");
const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const path = @import("../../repo/path.zig");
const paths = @import("../../resolve/paths.zig");
const symbols = @import("../../resolve/symbols.zig");

pub fn resolve(c: *Context, ref: Ref) !bool {
    const name = ref.name;

    if (ref.mode == .symbol or ref.mode == .namespace) {
        try symbols.resolve(c, ref, false);

        return false;
    }

    if (ref.mode == .file) {
        if (ref.repository_relative) return paths.resolve(c, ref);

        const base = try paths.base(c, ref) orelse return false;
        const extensions: []const []const u8 = if (std.fs.path.extension(base).len == 0) &.{".rb"} else &.{};
        _ = try c.probe(base, extensions, &.{});

        return false;
    }

    const roots: []const []const u8 = if (c.project()) |p| p.source_roots else &.{ "lib", "" };

    for (roots) |root| if (try path.normalize(c.scratch, root, name)) |base| if (try c.probe(base, &.{".rb"}, &.{})) return false;

    for (c.model.projects) |project| if (project.kind == .ruby and c.visible(project.manifest)) for (project.source_roots) |root| {
        if (try path.normalize(c.scratch, root, name)) |base| if (try c.probe(base, &.{".rb"}, &.{})) return false;
    };

    return true;
}
