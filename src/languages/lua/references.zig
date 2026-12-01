//! Literal package loads and namespace references for dynamic-language ecosystems.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (!std.mem.eql(u8, kind, "function_call")) return;
    const name = c.text(s.node.field(current, "name"));
    const module = std.mem.eql(u8, name, "require");
    if (!module and !std.mem.eql(u8, name, "dofile") and !std.mem.eql(u8, name, "loadfile")) return;
    const args = s.node.field(current, "arguments");
    if (s.node.namedChildCount(args) == 0) return c.dynamic(current);
    const path = try c.literal(s.node.namedChild(args, 0)) orelse return c.dynamic(current);
    try c.emit(.{ .kind = .lua, .name = path, .span = s.node.span(current), .mode = if (module) .module else .file });
}
