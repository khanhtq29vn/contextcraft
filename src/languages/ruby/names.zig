//! Ruby constant paths can reset lexical qualification with an absolute :: prefix.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const node = @import("../../syntax/node.zig");

pub fn qualified(c: *Context, current: ts.TSNode, local: []const u8) ![]const u8 {
    var parts: std.ArrayList([]const u8) = .empty;
    var declaration = current;
    var name = local;

    while (true) {
        const absolute = std.mem.startsWith(u8, name, "::");
        const part = if (absolute) name[2..] else name;
        if (part.len != 0) try parts.append(c.scratch, part);
        if (absolute) break;

        declaration = ts.ts_node_parent(declaration);
        while (!ts.ts_node_is_null(declaration) and !node.isAny(declaration, &.{ "module", "class" })) {
            declaration = ts.ts_node_parent(declaration);
        }
        if (ts.ts_node_is_null(declaration)) break;
        name = c.text(node.field(declaration, "name"));
    }

    std.mem.reverse([]const u8, parts.items);
    return std.mem.join(c.storage, "::", parts.items);
}
