//! Scala lexical packages, enclosing declarations, and quoted identifiers.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const node = @import("../../syntax/node.zig");
const qualification = @import("../../syntax/qualification.zig");

pub fn scope(c: *Context, current: ts.TSNode) ![]const u8 {
    var lineage: std.ArrayList(ts.TSNode) = .empty;
    var ancestor = current;

    while (!ts.ts_node_is_null(ancestor)) : (ancestor = ts.ts_node_parent(ancestor)) {
        try lineage.append(c.scratch, ancestor);
    }

    std.mem.reverse(ts.TSNode, lineage.items);
    var parts: std.ArrayList([]const u8) = .empty;

    for (lineage.items, 0..) |parent, i| {
        if (node.is(parent, "package_clause") and !ts.ts_node_is_null(node.field(parent, "body"))) {
            try parts.append(c.scratch, c.text(node.field(parent, "name")));
        }

        if (i + 1 == lineage.items.len) break;
        const child = lineage.items[i + 1];

        for (0..node.namedChildCount(parent)) |j| {
            const sibling = node.namedChild(parent, @intCast(j));
            if (ts.ts_node_eq(sibling, child)) break;
            if (node.is(sibling, "package_clause") and ts.ts_node_is_null(node.field(sibling, "body"))) {
                try parts.append(c.scratch, c.text(node.field(sibling, "name")));
            }
        }
    }

    return std.mem.join(c.storage, ".", parts.items);
}

pub fn qualified(c: *Context, current: ts.TSNode, local: []const u8) ![]const u8 {
    return qualification.qualified(current, unquote(local), .{
        .storage = c.storage,
        .scratch = c.scratch,
        .source = c.source,
        .prefix = try scope(c, current),
    }, enclosingName);
}

fn enclosingName(current: ts.TSNode, source: []const u8) []const u8 {
    if (!node.isAny(current, &.{ "class_definition", "object_definition", "trait_definition", "enum_definition", "package_object" })) return "";

    return unquote(node.text(node.field(current, "name"), source));
}

pub fn member(current: ts.TSNode) bool {
    return !node.hasAncestor(current, &.{ "function_definition", "function_declaration", "lambda_expression" });
}

pub fn unquote(name: []const u8) []const u8 {
    return if (name.len >= 2 and name[0] == '`' and name[name.len - 1] == '`') name[1 .. name.len - 1] else name;
}
