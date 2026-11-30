//! Local implementation details are excluded from declaration outlines.

const ts = @import("tree_sitter");
const node = @import("../../syntax/node.zig");

pub fn allows(first: ts.TSNode, _: ts.TSNode, _: bool, _: []const u8) bool {
    return !node.hasAncestor(first, &.{ "function_body", "lambda_literal" });
}
