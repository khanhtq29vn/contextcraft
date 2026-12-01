//! C/C++ initializer and local-declaration outline policy.

const std = @import("std");
const ts = @import("tree_sitter");
const node = @import("../../syntax/node.zig");

pub fn allows(first: ts.TSNode, last: ts.TSNode, inclusive: bool, source: []const u8) bool {
    if (node.hasAncestor(first, &.{ "compound_statement", "lambda_expression" })) return false;
    // The inner declarator already retains the name without its initializer.
    if (ts.ts_node_eq(first, last) and node.is(first, "init_declarator")) return false;

    return !inclusive or std.mem.indexOfAny(u8, node.text(last, source), "{}") == null;
}
