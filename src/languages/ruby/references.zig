//! Literal package loads and namespace references for dynamic-language ecosystems.

const names = @import("names.zig");
const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "module") or std.mem.eql(u8, kind, "class")) {
        try c.define(current, .namespace, try names.qualified(c, current, c.text(s.node.field(current, "name"))));
    } else if (std.mem.eql(u8, kind, "call")) {
        const method = c.text(s.node.field(current, "method"));
        const relative = std.mem.eql(u8, method, "require_relative");
        const load = std.mem.eql(u8, method, "load");
        if (relative or load or std.mem.eql(u8, method, "require") or std.mem.eql(u8, method, "autoload")) {
            const args = s.node.field(current, "arguments");
            const count = s.node.namedChildCount(args);
            const index: u32 = if (std.mem.eql(u8, method, "autoload")) 1 else 0;
            if (count <= index) return c.dynamic(current);
            const name = try c.literal(s.node.namedChild(args, index)) orelse return c.dynamic(current);
            try c.emit(.{ .kind = .ruby, .name = name, .span = s.node.span(current), .mode = if (relative or load) .file else .module, .repository_relative = load });
        }

        const receiver = s.node.field(current, "receiver");
        if (s.node.is(receiver, "constant") or s.node.is(receiver, "scope_resolution")) try c.emit(.{ .kind = .ruby, .name = c.text(receiver), .span = s.node.span(current), .mode = .namespace });
    } else if (std.mem.eql(u8, kind, "scope_resolution")) {
        const parent = ts.ts_node_parent(current);
        if (!s.node.is(parent, "class") and !s.node.is(parent, "module") and !s.node.is(parent, "scope_resolution")) try c.emit(.{ .kind = .ruby, .name = c.text(current), .span = s.node.span(current), .mode = .namespace });
    }
}
