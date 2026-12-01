//! Literal package loads and namespace references for dynamic-language ecosystems.

const names = @import("names.zig");
const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "namespace_definition")) {
        try c.define(current, .namespace, c.text(s.node.field(current, "name")));
    } else if (std.mem.eql(u8, kind, "namespace_use_declaration")) {
        const group = s.child(current, "namespace_use_group");
        const container = group orelse current;
        const prefix = if (group != null) (if (s.child(current, "namespace_name")) |name| c.text(name) else "") else "";

        for (0..s.node.namedChildCount(container)) |i| {
            const clause = s.node.namedChild(container, @intCast(i));
            if (!s.node.is(clause, "namespace_use_clause")) continue;
            for (0..s.node.namedChildCount(clause)) |j| {
                const value = s.node.namedChild(clause, @intCast(j));
                if (s.node.is(value, "qualified_name") or s.node.is(value, "namespace_name") or s.node.is(value, "name")) {
                    const name = if (prefix.len == 0) c.text(value) else try std.fmt.allocPrint(c.storage, "{s}\\{s}", .{ prefix, c.text(value) });
                    try c.emit(.{ .kind = .php, .name = std.mem.trimStart(u8, name, "\\"), .span = s.node.span(clause), .mode = .symbol });
                    break;
                }
            }
        }
    } else if (std.mem.eql(u8, kind, "include_expression") or std.mem.eql(u8, kind, "include_once_expression") or std.mem.eql(u8, kind, "require_expression") or std.mem.eql(u8, kind, "require_once_expression")) {
        if (s.node.namedChildCount(current) == 0) return c.dynamic(current);
        const value = s.node.namedChild(current, 0);
        if (s.node.is(value, "binary_expression") and std.mem.eql(u8, c.text(s.node.field(value, "left")), "__DIR__")) {
            const right = try c.literal(s.node.field(value, "right")) orelse return c.dynamic(current);
            if (!std.mem.startsWith(u8, right, "/")) return c.dynamic(current);
            try c.emit(.{ .kind = .php, .name = try std.fmt.allocPrint(c.storage, ".{s}", .{right}), .span = s.node.span(current), .mode = .file });
        } else try c.file(current, .php, value);
    } else if (std.mem.eql(u8, kind, "class_declaration") or std.mem.eql(u8, kind, "interface_declaration") or std.mem.eql(u8, kind, "trait_declaration") or std.mem.eql(u8, kind, "enum_declaration") or std.mem.eql(u8, kind, "function_definition")) {
        try c.define(current, .symbol, try names.qualified(c, current, c.text(s.node.field(current, "name"))));
    }
}
