const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "import_statement")) {
        for (0..s.node.namedChildCount(current)) |i| {
            var item = s.node.namedChild(current, @intCast(i));
            if (s.node.is(item, "aliased_import")) item = s.node.field(item, "name");
            if (s.node.is(item, "dotted_name")) try c.emit(.{ .kind = .python, .name = c.text(item), .span = s.node.span(current) });
        }
    } else if (std.mem.eql(u8, kind, "import_from_statement")) {
        const module = s.node.field(current, "module_name");
        var members: std.ArrayList([]const u8) = .empty;

        for (0..s.node.namedChildCount(current)) |i| {
            var item = s.node.namedChild(current, @intCast(i));
            if (ts.ts_node_eq(item, module)) continue;
            if (s.node.is(item, "aliased_import")) item = s.node.field(item, "name");
            if (s.node.is(item, "dotted_name")) try members.append(c.scratch, c.text(item));
        }

        try c.emit(.{ .kind = .python, .name = c.text(module), .span = s.node.span(current), .members = try c.storage.dupe([]const u8, members.items) });
    } else if (std.mem.eql(u8, kind, "call")) {
        const function = c.text(s.node.field(current, "function"));
        if (!std.mem.eql(u8, function, "importlib.import_module") and !std.mem.eql(u8, function, "__import__")) return;
        const args = s.node.field(current, "arguments");
        if (s.node.namedChildCount(args) == 0) return c.dynamic(current);
        const name = try c.literal(s.node.namedChild(args, 0)) orelse return c.dynamic(current);
        try c.emit(.{ .kind = .python, .name = name, .span = s.node.span(current) });
    }

    if (std.mem.eql(u8, kind, "class_definition") or std.mem.eql(u8, kind, "function_definition")) try c.define(current, .symbol, c.text(s.node.field(current, "name")));
}
