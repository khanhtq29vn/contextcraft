const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "fragment_definition")) {
        if (s.child(current, "fragment_name")) |name| try c.define(current, .fragment, c.text(name));
    } else if (std.mem.eql(u8, kind, "fragment_spread")) {
        if (s.child(current, "fragment_name")) |name| try c.emit(.{ .kind = .graphql, .name = c.text(name), .span = s.node.span(current), .mode = .symbol });
    } else if (std.mem.eql(u8, kind, "comment")) {
        const raw = std.mem.trimStart(u8, c.text(current), "# \t");
        if (!std.mem.startsWith(u8, raw, "import ") and !std.mem.startsWith(u8, raw, "import\t")) return;
        var value = std.mem.trimStart(u8, raw[6..], " \t");
        if (std.mem.indexOf(u8, value, " from ")) |from| value = std.mem.trimStart(u8, value[from + 6 ..], " \t");
        const path = s.literalText(std.mem.trim(u8, value, " \t\r\n")) orelse return c.dynamic(current);
        try c.emit(.{ .kind = .graphql, .name = path, .span = s.node.span(current), .mode = .file });
    }
}
