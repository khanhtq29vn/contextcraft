const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

/// Java and Kotlin have one qualified target per import node.
pub fn import(comptime names: type, c: *Context, current: ts.TSNode) !void {
    var raw = std.mem.trim(u8, c.text(current), " \t\r\n;");
    raw = std.mem.trimStart(u8, raw["import".len..], " \t");
    if (std.mem.startsWith(u8, raw, "static ")) raw = std.mem.trimStart(u8, raw[7..], " \t");
    if (std.mem.indexOf(u8, raw, " as ")) |alias| raw = raw[0..alias];
    const namespace = std.mem.endsWith(u8, raw, ".*");
    const name = try s.compact(c.storage, if (namespace) raw[0 .. raw.len - 2] else raw);
    try c.emit(.{ .kind = .jvm, .name = name, .scope = try names.scope(c, current), .span = s.node.span(current), .mode = if (namespace) .namespace else .symbol });
}

pub fn define(comptime names: type, c: *Context, current: ts.TSNode) !void {
    if (!names.member(current)) return;
    const name = s.node.field(current, "name");
    if (!ts.ts_node_is_null(name)) try defineName(names, c, current, c.text(name));
}

pub fn defineName(comptime names: type, c: *Context, current: ts.TSNode, name: []const u8) !void {
    if (name.len > 0) try c.define(current, .symbol, try names.qualified(c, current, name));
}
