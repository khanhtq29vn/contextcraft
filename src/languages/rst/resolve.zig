const std = @import("std");
const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const path = @import("../../repo/path.zig");
const paths = @import("../../resolve/paths.zig");
const zlob = @import("zlob");

pub const policy: @import("../../resolve/Candidates.zig").Policy = .{ .cardinality = .multiple };

pub fn resolve(c: *Context, ref: Ref) !bool {
    if (ref.mode == .file) return paths.resolve(c, ref);

    const base = try path.normalize(c.scratch, path.directory(c.sources[c.importer].path), ref.name) orelse return false;
    if (try c.exact(base)) return false;

    if (ref.mode == .glob and std.fs.path.extension(base).len > 0) {
        try resolveGlob(c, base);

        return false;
    }

    for ([_][]const u8{ ".rst", ".md" }) |suffix| {
        if (ref.mode == .glob) {
            try resolveGlob(c, try std.fmt.allocPrint(c.scratch, "{s}{s}", .{ base, suffix }));
        } else if (try c.pathId(base, "", suffix)) |id| {
            try c.add(id);
        }
    }

    return false;
}

fn resolveGlob(c: *Context, pattern: []const u8) !void {
    const flags: zlob.ZlobFlags = .{ .doublestar_recursive = true, .noescape = true };
    var compiled = try zlob.CompiledPattern.compilePathname(c.scratch, pattern, flags);
    defer compiled.deinit();

    for (c.sources, 0..) |file, id| {
        if (file.language != .rst and file.language != .markdown) continue;
        if (compiled.matches(file.path, flags)) try c.add(id);
    }
}
