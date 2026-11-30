//! Only literal preprocessor conditions are evaluated. Unknown symbols stay possible.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn active(c: *Context, current: ts.TSNode) bool {
    var child = current;
    var parent = ts.ts_node_parent(child);

    while (!ts.ts_node_is_null(parent)) {
        if (s.node.is(parent, "preproc_if") or s.node.is(parent, "preproc_elif")) {
            const alternative = s.node.field(parent, "alternative");
            const alternate = !ts.ts_node_is_null(alternative) and ts.ts_node_eq(child, alternative);
            const condition = constant(c, s.node.field(parent, "condition"), 0);
            if (condition) |value| {
                if ((!alternate and !value) or (alternate and value)) return false;
            }
        }
        child = parent;
        parent = ts.ts_node_parent(parent);
    }

    return true;
}

fn constant(c: *Context, node: ts.TSNode, depth: usize) ?bool {
    if (depth >= 32 or ts.ts_node_is_null(node)) return null;
    const text = std.mem.trim(u8, c.text(node), " \t\r\n");
    if (std.mem.eql(u8, text, "true")) return true;
    if (std.mem.eql(u8, text, "false")) return false;
    if (s.node.is(node, "parenthesized_expression") and s.node.namedChildCount(node) == 1) return constant(c, s.node.namedChild(node, 0), depth + 1);
    if (s.node.is(node, "unary_expression") and text.len > 0 and text[0] == '!') {
        const operand = constant(c, s.node.namedChild(node, 0), depth + 1) orelse return null;
        return !operand;
    }
    return null;
}
