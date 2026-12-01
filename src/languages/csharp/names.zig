//! Named types are normalized structurally, including generic and alias qualifiers.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");
const qualification = @import("../../syntax/qualification.zig");

pub fn scope(c: *Context, current: ts.TSNode) ![]const u8 {
    return qualified(c, current, "");
}

pub fn qualified(c: *Context, current: ts.TSNode, local: []const u8) ![]const u8 {
    return qualification.qualified(current, local, .{
        .storage = c.storage,
        .scratch = c.scratch,
        .source = c.source,
        .prefix = fileNamespace(c),
    }, enclosingName);
}

fn fileNamespace(c: *Context) []const u8 {
    if (c.file_namespace) |cached| return cached;

    var prefix: []const u8 = "";

    for (0..s.node.namedChildCount(c.root)) |i| {
        const declaration = s.node.namedChild(c.root, @intCast(i));
        if (s.node.is(declaration, "file_scoped_namespace_declaration")) {
            prefix = c.text(s.node.field(declaration, "name"));
            break;
        }
    }

    c.file_namespace = prefix;
    return prefix;
}

fn enclosingName(current: ts.TSNode, source: []const u8) []const u8 {
    if (!s.node.isAny(current, &.{ "namespace_declaration", "class_declaration", "struct_declaration", "record_declaration", "interface_declaration" })) return "";

    return s.node.text(s.node.field(current, "name"), source);
}

pub fn typeName(c: *Context, current: ts.TSNode, depth: usize) error{OutOfMemory}![]const u8 {
    if (depth >= 32) return "";
    if (s.node.is(current, "identifier")) return std.mem.trimStart(u8, c.text(current), "@");
    if (s.node.is(current, "generic_name")) {
        const name = s.child(current, "identifier") orelse return "";
        return std.mem.trimStart(u8, c.text(name), "@");
    }
    if (s.node.is(current, "qualified_name")) {
        const qualifier = try typeName(c, s.node.field(current, "qualifier"), depth + 1);
        const name = try typeName(c, s.node.field(current, "name"), depth + 1);
        if (qualifier.len == 0 or name.len == 0) return "";
        return std.fmt.allocPrint(c.storage, "{s}.{s}", .{ qualifier, name });
    }
    if (s.node.is(current, "alias_qualified_name")) {
        const alias = c.text(s.node.field(current, "alias"));
        const name = try typeName(c, s.node.field(current, "name"), depth + 1);
        return std.fmt.allocPrint(c.storage, "{s}::{s}", .{ alias, name });
    }
    return "";
}

pub fn typePosition(current: ts.TSNode) bool {
    const parent = ts.ts_node_parent(current);
    if (ts.ts_node_is_null(parent)) return false;
    const field = s.node.field(parent, "type");
    if (!ts.ts_node_is_null(field) and ts.ts_node_eq(field, current)) return true;
    return s.node.isAny(parent, &.{
        "base_list",
        "type_argument_list",
        "type_constraint",
        "type_pattern",
        "nullable_type",
        "array_type",
        "pointer_type",
        "tuple_element",
    });
}
