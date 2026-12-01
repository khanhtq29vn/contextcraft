const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "block")) {
        const type_node = s.child(current, "identifier") orelse return;
        if (!std.mem.eql(u8, c.text(type_node), "module")) return;
        const body = s.child(current, "body") orelse return;

        for (0..s.node.namedChildCount(body)) |i| {
            const attribute = s.node.namedChild(body, @intCast(i));
            if (!s.node.is(attribute, "attribute")) continue;
            const key = s.child(attribute, "identifier") orelse continue;
            if (!std.mem.eql(u8, c.text(key), "source")) continue;
            const string = firstLiteral(attribute, 0) orelse {
                try c.dynamic(current);
                continue;
            };

            const path = try c.literal(string) orelse {
                try c.dynamic(current);
                continue;
            };

            try c.emit(.{ .kind = .hcl, .name = path, .span = s.node.span(current) });
        }
    } else if (std.mem.eql(u8, kind, "function_call")) {
        const function = s.child(current, "identifier") orelse return;
        if (!std.mem.eql(u8, c.text(function), "file") and !std.mem.eql(u8, c.text(function), "templatefile")) return;
        const value = firstLiteral(current, 0) orelse return c.dynamic(current);
        try c.file(current, .asset, value);
    }
}

fn firstLiteral(current: ts.TSNode, depth: usize) ?ts.TSNode {
    if (depth > 6) return null;
    if (s.node.is(current, "string_lit")) return current;

    for (0..s.node.namedChildCount(current)) |i| if (firstLiteral(s.node.namedChild(current, @intCast(i)), depth + 1)) |value| return value;

    return null;
}
