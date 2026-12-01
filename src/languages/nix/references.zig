//! Literal paths contribute edges, computed imports remain unresolved.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    if (s.node.is(current, "path_expression")) {
        for (0..s.node.namedChildCount(current)) |i| {
            if (s.node.is(s.node.namedChild(current, @intCast(i)), "interpolation")) return c.dynamic(current);
        }
        try c.emit(.{ .kind = .nix, .name = c.text(current), .span = s.node.span(current), .mode = .file });
    } else if (s.node.is(current, "binding")) {
        const key = c.text(s.node.field(current, "attrpath"));
        var input = std.mem.startsWith(u8, key, "inputs.") and std.mem.endsWith(u8, key, ".url");
        if (std.mem.eql(u8, key, "url") or std.mem.endsWith(u8, key, ".url")) {
            var parent = ts.ts_node_parent(current);
            while (!ts.ts_node_is_null(parent)) : (parent = ts.ts_node_parent(parent)) {
                if (!s.node.is(parent, "binding")) continue;
                const ancestor = c.text(s.node.field(parent, "attrpath"));
                if (std.mem.eql(u8, ancestor, "inputs") or std.mem.startsWith(u8, ancestor, "inputs.")) input = true;
            }
        }
        if (!input) return;
        const expression = s.node.field(current, "expression");
        if (!s.node.is(expression, "string_expression")) return c.dynamic(current);
        const value = try c.literal(expression) orelse return c.dynamic(current);
        if (!std.mem.startsWith(u8, value, "path:")) return;
        try c.emit(.{ .kind = .nix, .name = value[5..], .span = s.node.span(current) });
    } else {
        const function = c.text(s.node.field(current, "function"));
        if (!std.mem.eql(u8, function, "import") and !std.mem.eql(u8, function, "builtins.import")) return;
        const argument = s.node.field(current, "argument");
        if (s.node.is(argument, "path_expression")) return;
        if (s.node.is(argument, "spath_expression")) {
            try c.emit(.{ .kind = .nix, .name = c.text(argument), .span = s.node.span(current) });
            return;
        }
        if (!s.node.is(argument, "string_expression")) return c.dynamic(current);
        const value = try c.literal(argument) orelse return c.dynamic(current);
        try c.emit(.{ .kind = .nix, .name = value, .span = s.node.span(current), .mode = .file });
    }
}
