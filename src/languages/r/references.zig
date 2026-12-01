//! Literal package loads and namespace references for dynamic-language ecosystems.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "namespace_operator")) {
        const package = s.node.field(current, "lhs");
        try c.emit(.{ .kind = .r, .name = c.text(package), .span = s.node.span(current) });
    } else if (std.mem.eql(u8, kind, "call")) {
        const function = c.text(s.node.field(current, "function"));
        const source = std.mem.eql(u8, function, "source") or std.mem.eql(u8, function, "sys.source");
        if (!source and !std.mem.eql(u8, function, "library") and !std.mem.eql(u8, function, "require") and !std.mem.eql(u8, function, "requireNamespace") and !std.mem.eql(u8, function, "loadNamespace")) return;
        const args = s.node.field(current, "arguments");
        if (s.node.namedChildCount(args) == 0) return c.dynamic(current);
        const value = s.node.field(s.node.namedChild(args, 0), "value");
        const name = (try c.literal(value)) orelse if (!source and s.node.is(value, "identifier")) c.text(value) else return c.dynamic(current);
        try c.emit(.{ .kind = .r, .name = name, .span = s.node.span(current), .mode = if (source) .file else .module });
    }
}
