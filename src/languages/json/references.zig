const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (!std.mem.eql(u8, kind, "pair")) return;
    const key = try c.literal(s.node.field(current, "key")) orelse return;
    if (!std.mem.eql(u8, key, "$ref") and !std.mem.eql(u8, key, "$schema")) return;
    try c.file(current, .json, s.node.field(current, "value"));
}
