//! SCSS-specific module loading supplements shared CSS reference extraction.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");
const paths = @import("../css/paths.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    try @import("../css/references.zig").collect(c, current);

    const kind = s.node.kind(current);

    if (!std.mem.eql(u8, kind, "include_statement")) return;
    const function = s.child(current, "identifier") orelse return;
    if (!try metaLoad(c, c.text(function))) return;
    const args = s.child(current, "arguments") orelse return;
    if (s.node.namedChildCount(args) == 0) return;

    const value = s.node.namedChild(args, 0);
    const path = try paths.decode(c, c.text(value)) orelse return c.dynamic(current);
    try c.emit(.{ .kind = .scss, .name = path, .span = s.node.span(current), .mode = .file });
}

fn metaLoad(c: *Context, function: []const u8) !bool {
    for (0..s.node.namedChildCount(c.root)) |i| {
        const use = s.node.namedChild(c.root, @intCast(i));
        if (!s.node.is(use, "use_statement")) continue;
        const module = s.child(use, "string_value") orelse continue;
        const name = try paths.decode(c, c.text(module)) orelse continue;
        if (!std.mem.eql(u8, name, "sass:meta")) continue;
        const alias = if (s.child(use, "as_clause")) |clause| std.mem.trim(u8, c.text(clause)[2..], " \t") else "meta";
        const expected = if (std.mem.eql(u8, alias, "*")) "load-css" else try std.fmt.allocPrint(c.scratch, "{s}.load-css", .{alias});
        if (std.mem.eql(u8, expected, function)) return true;
    }
    return false;
}
