//! Literal package loads and namespace references for dynamic-language ecosystems.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "call")) {
        const target = s.node.field(current, "target");
        const name = c.text(target);
        const args = s.child(current, "arguments") orelse return;
        if (std.mem.eql(u8, name, "defmodule") or std.mem.eql(u8, name, "defprotocol") or std.mem.eql(u8, name, "defimpl")) {
            if (s.node.namedChildCount(args) != 0) try c.define(current, .namespace, c.text(s.node.namedChild(args, 0)));
        } else if (std.mem.eql(u8, name, "alias") or std.mem.eql(u8, name, "import") or std.mem.eql(u8, name, "require") or std.mem.eql(u8, name, "use")) {
            if (s.node.namedChildCount(args) == 0) return;
            const value = s.node.namedChild(args, 0);
            try aliases(c, current, value, "", 0);
        }
    } else if (std.mem.eql(u8, kind, "dot")) {
        const left = s.node.field(current, "left");
        if (s.child(current, "tuple") == null and s.node.is(left, "alias")) try c.emit(.{ .kind = .elixir, .name = c.text(left), .span = s.node.span(current) });
    }
}

fn aliases(c: *Context, origin: ts.TSNode, value: ts.TSNode, prefix: []const u8, depth: usize) !void {
    if (depth >= 8) return c.dynamic(origin);
    if (s.node.is(value, "alias")) {
        const name = if (prefix.len == 0) c.text(value) else try std.fmt.allocPrint(c.storage, "{s}.{s}", .{ prefix, c.text(value) });
        try c.emit(.{ .kind = .elixir, .name = name, .span = s.node.span(origin) });
    } else if (s.node.is(value, "dot")) {
        const left = s.node.field(value, "left");
        const tuple = s.child(value, "tuple") orelse return c.dynamic(origin);
        if (!s.node.is(left, "alias")) return c.dynamic(origin);
        const base = if (prefix.len == 0) c.text(left) else try std.fmt.allocPrint(c.storage, "{s}.{s}", .{ prefix, c.text(left) });
        for (0..s.node.namedChildCount(tuple)) |i| try aliases(c, origin, s.node.namedChild(tuple, @intCast(i)), base, depth + 1);
    } else try c.dynamic(origin);
}
