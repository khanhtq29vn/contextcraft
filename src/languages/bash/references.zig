const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (!std.mem.eql(u8, kind, "command")) return;
    const name = c.text(s.node.field(current, "name"));
    if (!std.mem.eql(u8, name, "source") and !std.mem.eql(u8, name, ".")) return;
    const argument_node = s.node.field(current, "argument");
    var path = (try c.literal(argument_node)) orelse c.text(argument_node);
    if (std.mem.indexOfAny(u8, path, "$`{}\\\x00") != null) return c.dynamic(current);
    if (path.len == 0) return c.dynamic(current);
    if (!std.mem.startsWith(u8, path, ".")) path = try std.fmt.allocPrint(c.storage, "./{s}", .{path});
    try c.emit(.{ .kind = .bash, .name = path, .span = s.node.span(current), .mode = .file });
}
