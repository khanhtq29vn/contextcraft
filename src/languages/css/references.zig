const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const paths = @import("paths.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "import_statement") or std.mem.eql(u8, kind, "use_statement") or std.mem.eql(u8, kind, "forward_statement")) {
        for (0..s.node.namedChildCount(current)) |i| {
            const value = s.node.namedChild(current, @intCast(i));
            if (!s.node.is(value, "string_value")) continue;
            const path = try paths.decode(c, c.text(value)) orelse return c.dynamic(current);
            try c.emit(.{ .kind = if (c.language == .scss) .scss else .css, .name = path, .span = s.node.span(current), .mode = .file });
        }
    } else if (std.mem.eql(u8, kind, "declaration")) {
        const property = s.child(current, "property_name") orelse return;
        if (!std.mem.eql(u8, c.text(property), "composes") and !std.mem.eql(u8, c.text(property), "compose-with")) return;
        var from = false;
        for (0..s.node.namedChildCount(current)) |i| {
            const part = s.node.namedChild(current, @intCast(i));
            if (std.mem.eql(u8, c.text(part), "from")) from = true;
        }
        if (!from) return;
        for (0..s.node.namedChildCount(current)) |i| {
            const value = s.node.namedChild(current, @intCast(i));
            if (s.node.is(value, "string_value")) try emit(c, current, value, .css);
        }
    } else if (std.mem.eql(u8, kind, "call_expression")) {
        const function = s.child(current, "function_name") orelse return;
        const name = c.text(function);
        if (std.ascii.eqlIgnoreCase(name, "image-set") or std.ascii.eqlIgnoreCase(name, "-webkit-image-set")) {
            const args = s.child(current, "arguments") orelse return;
            for (0..s.node.namedChildCount(args)) |i| {
                const value = s.node.namedChild(args, @intCast(i));
                if (s.node.is(value, "string_value")) try emit(c, current, value, .asset);
            }
            return;
        }
        if (!std.ascii.eqlIgnoreCase(name, "url")) return;
        const args = s.child(current, "arguments") orelse return;
        if (s.node.namedChildCount(args) == 0) return;
        const raw = c.text(args);
        if (raw.len < 2 or raw[0] != '(' or raw[raw.len - 1] != ')') return c.dynamic(current);
        const path = try paths.decode(c, raw[1 .. raw.len - 1]) orelse return c.dynamic(current);
        if (std.mem.indexOfAny(u8, path, "$(){}\x00") != null) return c.dynamic(current);
        try c.emit(.{ .kind = .asset, .name = path, .span = s.node.span(current), .mode = .file });
    }
}

fn emit(c: *Context, origin: ts.TSNode, value: ts.TSNode, kind: @import("../../analysis/references.zig").ImportKind) !void {
    const path = try paths.decode(c, c.text(value)) orelse return c.dynamic(origin);
    try c.emit(.{ .kind = kind, .name = path, .span = s.node.span(origin), .mode = .file });
}
