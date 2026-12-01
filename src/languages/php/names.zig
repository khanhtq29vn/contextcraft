//! PHP declaration qualification.

const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const node = @import("../../syntax/node.zig");
const qualification = @import("../../syntax/qualification.zig");

pub fn qualified(c: *Context, current: ts.TSNode, local: []const u8) ![]const u8 {
    var prefix: []const u8 = "";

    for (0..node.namedChildCount(c.root)) |i| {
        const declaration = node.namedChild(c.root, @intCast(i));
        if (ts.ts_node_start_byte(declaration) > ts.ts_node_start_byte(current)) break;
        if (node.is(declaration, "namespace_definition") and ts.ts_node_is_null(node.field(declaration, "body"))) {
            prefix = c.text(node.field(declaration, "name"));
        }
    }

    return qualification.qualified(current, local, .{
        .storage = c.storage,
        .scratch = c.scratch,
        .source = c.source,
        .prefix = prefix,
        .separator = "\\",
    }, enclosingName);
}

fn enclosingName(current: ts.TSNode, source: []const u8) []const u8 {
    if (!node.isAny(current, &.{ "namespace_definition", "class_declaration", "interface_declaration" })) return "";

    return node.text(node.field(current, "name"), source);
}
