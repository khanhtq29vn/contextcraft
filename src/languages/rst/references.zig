const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (!std.mem.eql(u8, kind, "directive")) return;
    const name = c.text(s.node.field(current, "name"));
    const body = s.node.field(current, "body");
    if (std.mem.eql(u8, name, "toctree")) return toctree(c, body);
    if (!std.mem.eql(u8, name, "include") and !std.mem.eql(u8, name, "literalinclude") and !std.mem.eql(u8, name, "image") and !std.mem.eql(u8, name, "figure")) return;

    const arguments = s.child(body, "arguments") orelse return;
    const path = std.mem.trim(u8, c.text(arguments), " \t\r\n");
    try c.emit(.{ .kind = .rst, .name = path, .span = s.node.span(current), .mode = .file });
}

fn toctree(c: *Context, body: ts.TSNode) !void {
    const content = s.child(body, "content") orelse return;
    var lines = std.mem.splitScalar(u8, c.text(content), '\n');

    while (lines.next()) |line| {
        const entry = std.mem.trim(u8, line, " \t\r");
        const path = if (std.mem.endsWith(u8, entry, ">")) labeled: {
            const start = std.mem.lastIndexOfScalar(u8, entry, '<') orelse continue;
            break :labeled std.mem.trim(u8, entry[start + 1 .. entry.len - 1], " \t");
        } else entry;
        if (path.len == 0 or std.mem.indexOfScalar(u8, "/~:<", path[0]) != null or std.mem.eql(u8, path, "self")) continue;

        try c.emit(.{
            .kind = .rst,
            .name = path,
            .span = s.node.span(content),
            .mode = if (std.mem.indexOfAny(u8, path, "*?[") != null) .glob else .module,
        });
    }
}
