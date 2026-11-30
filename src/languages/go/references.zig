const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "import_spec")) {
        const path = try c.literal(s.node.field(current, "path")) orelse return c.dynamic(current);
        try c.emit(.{ .kind = .go, .name = path, .span = s.node.span(current), .alias = if (ts.ts_node_is_null(s.node.field(current, "name"))) null else c.text(s.node.field(current, "name")) });
    } else if (std.mem.eql(u8, kind, "package_clause")) {
        if (s.node.namedChildCount(current) != 0) try c.define(current, .namespace, c.text(s.node.namedChild(current, 0)));
    } else if (std.mem.eql(u8, kind, "comment")) {
        const value = std.mem.trim(u8, c.text(current), " \t\r\n");
        const prefix = "//go:embed";
        if (!std.mem.startsWith(u8, value, prefix) or value.len == prefix.len or !std.ascii.isWhitespace(value[prefix.len])) return;
        var rest = std.mem.trimStart(u8, value[prefix.len..], " \t");

        while (rest.len > 0) {
            var end: usize = 0;
            var path: []const u8 = undefined;
            if (rest[0] == '"' or rest[0] == '`') {
                end = 1;

                while (end < rest.len and rest[end] != rest[0]) : (end += 1) {
                    if (rest[end] == '\\' and rest[0] == '"') return c.dynamic(current);
                }

                if (end == rest.len) return c.dynamic(current);
                path = rest[1..end];
                end += 1;
            } else {
                while (end < rest.len and !std.ascii.isWhitespace(rest[end])) end += 1;
                path = rest[0..end];
            }

            const include_hidden = std.mem.startsWith(u8, path, "all:");
            try c.emit(.{ .kind = .asset, .name = if (include_hidden) path[4..] else path, .span = s.node.span(current), .mode = .glob, .include_hidden = include_hidden });
            rest = std.mem.trimStart(u8, rest[end..], " \t");
        }
    }
}
