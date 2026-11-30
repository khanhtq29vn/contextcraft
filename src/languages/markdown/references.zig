const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "link_destination")) {
        var path = c.text(current);
        if (std.mem.startsWith(u8, path, "<") and std.mem.endsWith(u8, path, ">")) path = path[1 .. path.len - 1];
        try c.emit(.{ .kind = .markdown, .name = path, .span = s.node.span(current), .mode = .file });
    }
}
