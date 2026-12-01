const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");
const names = @import("names.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (!@import("conditions.zig").active(c, current)) return;

    if (std.mem.eql(u8, kind, "using_directive")) {
        const count = s.node.namedChildCount(current);
        if (count == 0) return;
        const target = s.node.namedChild(current, count - 1);
        const alias = s.node.field(current, "name");
        const global = std.mem.startsWith(u8, std.mem.trimStart(u8, c.text(current), " \t\r\n"), "global");
        try emitTypes(c, current, target, if (ts.ts_node_is_null(alias)) null else c.text(alias), global, false, 0);
    } else if (std.mem.eql(u8, kind, "namespace_declaration") or std.mem.eql(u8, kind, "file_scoped_namespace_declaration")) {
        const name = c.text(s.node.field(current, "name"));
        try c.define(current, .namespace, if (std.mem.eql(u8, kind, "file_scoped_namespace_declaration")) name else try names.qualified(c, current, name));
    } else if (s.node.isAny(current, &.{
        "class_declaration",
        "interface_declaration",
        "struct_declaration",
        "enum_declaration",
        "record_declaration",
        "delegate_declaration",
    })) {
        try c.define(current, .symbol, try names.qualified(c, current, c.text(s.node.field(current, "name"))));
    } else if (names.typePosition(current)) {
        // A using directive already emits every component of its target type.
        var parent = ts.ts_node_parent(current);
        while (!ts.ts_node_is_null(parent)) : (parent = ts.ts_node_parent(parent)) {
            if (s.node.is(parent, "using_directive")) return;
        }
        try emitTypes(c, current, current, null, false, true, 0);
    }
}

fn emitTypes(c: *Context, origin: ts.TSNode, current: ts.TSNode, alias: ?[]const u8, global: bool, usage: bool, depth: usize) error{OutOfMemory}!void {
    if (depth >= 32) return c.dynamic(origin);
    const name = try names.typeName(c, current, 0);
    if (name.len > 0) {
        try c.emit(.{ .kind = .dotnet, .name = name, .scope = try names.scope(c, origin), .span = s.node.span(origin), .mode = if (usage) .symbol else .namespace, .alias = alias, .global = global, .usage = usage });
        try genericArguments(c, origin, current, global, depth + 1);
    } else {
        const type_field = s.node.field(current, "type");
        if (!ts.ts_node_is_null(type_field)) return emitTypes(c, origin, type_field, alias, global, usage, depth + 1);
        for (0..s.node.namedChildCount(current)) |i| try emitTypes(c, origin, s.node.namedChild(current, @intCast(i)), alias, global, usage, depth + 1);
    }
}

fn genericArguments(c: *Context, origin: ts.TSNode, current: ts.TSNode, global: bool, depth: usize) error{OutOfMemory}!void {
    if (depth >= 32) return;
    for (0..s.node.namedChildCount(current)) |i| {
        const child = s.node.namedChild(current, @intCast(i));
        if (s.node.is(child, "type_argument_list")) {
            try emitTypes(c, origin, child, null, global, true, depth + 1);
        } else if (s.node.is(child, "qualified_name") or s.node.is(child, "generic_name") or s.node.is(child, "alias_qualified_name")) {
            try genericArguments(c, origin, child, global, depth + 1);
        }
    }
}
