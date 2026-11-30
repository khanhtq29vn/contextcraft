//! Small, non-owning Tree-sitter helpers. Nodes never outlive their tree.

const std = @import("std");
const ts = @import("tree_sitter");
const Span = @import("../analysis/Outline.zig").Span;

pub fn is(node: ts.TSNode, name: []const u8) bool {
    return !ts.ts_node_is_null(node) and std.mem.eql(u8, std.mem.span(ts.ts_node_type(node)), name);
}

pub fn isAny(current: ts.TSNode, names: []const []const u8) bool {
    if (ts.ts_node_is_null(current)) return false;
    const actual = std.mem.span(ts.ts_node_type(current));

    for (names) |name| {
        if (std.mem.eql(u8, actual, name)) return true;
    }

    return false;
}

pub fn field(node: ts.TSNode, name: []const u8) ts.TSNode {
    if (ts.ts_node_is_null(node)) return node;

    return ts.ts_node_child_by_field_name(node, name.ptr, @intCast(name.len));
}

pub fn span(node: ts.TSNode) Span {
    if (ts.ts_node_is_null(node)) return .{ .start = 0, .end = 0 };

    return .{ .start = ts.ts_node_start_byte(node), .end = ts.ts_node_end_byte(node) };
}

pub fn text(node: ts.TSNode, source: []const u8) []const u8 {
    if (ts.ts_node_is_null(node)) return "";
    const range = span(node);

    return if (range.valid(source)) source[range.start..range.end] else "";
}

/// Strict literal handling: no interpolation or escape evaluation.
pub fn quoted(value: []const u8) ?[]const u8 {
    if (value.len < 2 or value[0] != '"' or value[value.len - 1] != '"') return null;
    const inner = value[1 .. value.len - 1];
    if (inner.len == 0 or std.mem.indexOfAny(u8, inner, "\\\x00\r\n") != null) return null;

    return inner;
}

/// Tree-sitter's child APIs require non-null nodes, including optional fields.
pub fn namedChildCount(current: ts.TSNode) u32 {
    return if (ts.ts_node_is_null(current)) 0 else ts.ts_node_named_child_count(current);
}

pub fn namedChild(current: ts.TSNode, index: u32) ts.TSNode {
    return if (ts.ts_node_is_null(current)) current else ts.ts_node_named_child(current, index);
}

/// Inspect strict ancestors using node kinds supplied by the caller.
pub fn hasAncestor(current: ts.TSNode, names: []const []const u8) bool {
    var parent = ts.ts_node_parent(current);

    while (!ts.ts_node_is_null(parent)) : (parent = ts.ts_node_parent(parent)) {
        if (isAny(parent, names)) return true;
    }

    return false;
}

pub fn kind(current: ts.TSNode) []const u8 {
    return if (ts.ts_node_is_null(current)) "" else std.mem.span(ts.ts_node_type(current));
}

/// Includes the current node and limits descent to the supplied number of edges.
pub fn firstMatching(current: ts.TSNode, names: []const []const u8, depth: usize) ?ts.TSNode {
    if (isAny(current, names)) return current;
    if (depth == 0) return null;

    for (0..namedChildCount(current)) |i| {
        if (firstMatching(namedChild(current, @intCast(i)), names, depth - 1)) |found| return found;
    }

    return null;
}
