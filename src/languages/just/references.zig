const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "import") or std.mem.eql(u8, kind, "module")) {
        const module = std.mem.eql(u8, kind, "module");
        const alias = if (module) c.text(s.node.field(current, "name")) else null;
        const value = s.node.firstMatching(current, &.{"string"}, 5);
        const path = if (value) |literal| try c.literal(literal) orelse return c.dynamic(current) else if (alias) |name| try std.fmt.allocPrint(c.storage, "{s}.just", .{name}) else return c.dynamic(current);
        try c.emit(.{ .kind = .just, .name = path, .span = s.node.span(current), .mode = .file, .alias = alias });
    } else if (std.mem.eql(u8, kind, "recipe_header")) {
        try c.define(current, .recipe, c.text(s.node.field(current, "name")));
        const dependencies = s.child(current, "dependencies") orelse return;

        for (0..s.node.namedChildCount(dependencies)) |i| {
            const dependency = s.node.namedChild(dependencies, @intCast(i));
            const name = c.text(s.node.field(dependency, "name"));
            try c.emit(.{ .kind = .just, .name = name, .span = s.node.span(dependency), .mode = .target });
        }
    }
}
