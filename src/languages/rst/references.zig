const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (!std.mem.eql(u8, kind, "directive")) return;
    const name = c.text(s.node.field(current, "name"));
    if (!std.mem.eql(u8, name, "include") and !std.mem.eql(u8, name, "literalinclude") and !std.mem.eql(u8, name, "image") and !std.mem.eql(u8, name, "figure")) return;
    const body = s.node.field(current, "body");
    const arguments = s.child(body, "arguments") orelse return;
    const path = std.mem.trim(u8, c.text(arguments), " \t\r\n");
    try c.emit(.{ .kind = .rst, .name = path, .span = s.node.span(current), .mode = .file });
}
