//! C++ named modules, partitions, and header units supplement C includes.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    if (ts.ts_node_has_error(current)) return;
    try @import("../c/references.zig").collect(c, current);

    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "module_declaration")) {
        const name = try moduleName(c, current);
        const partition = s.node.field(current, "partition");
        if (name.len > 0 and (!ts.ts_node_is_null(partition) or std.mem.startsWith(u8, std.mem.trimStart(u8, c.text(current), " \t\r\n"), "export"))) try c.define(current, .symbol, name);
    } else if (std.mem.eql(u8, kind, "import_declaration")) {
        const header = s.node.field(current, "header");
        if (!ts.ts_node_is_null(header)) {
            const raw = c.text(header);
            if (raw.len >= 2 and raw[0] == '<' and raw[raw.len - 1] == '>') {
                try c.references.append(c.scratch, .{ .c_system_include = .{ .path = raw[1 .. raw.len - 1], .span = s.node.span(current) } });
            } else {
                const path = try c.literal(header) orelse return c.dynamic(current);
                try c.references.append(c.scratch, .{ .c_include = .{ .path = path, .span = s.node.span(current) } });
            }
            return;
        }
        var name = try moduleName(c, current);
        if (std.mem.startsWith(u8, name, ":")) {
            const base = try currentModule(c);
            if (base.len == 0) return c.dynamic(current);
            name = try std.fmt.allocPrint(c.storage, "{s}{s}", .{ base, name });
        }
        try c.emit(.{ .kind = .cpp, .name = name, .span = s.node.span(current), .mode = .symbol });
    }
}

fn moduleName(c: *Context, current: ts.TSNode) ![]const u8 {
    const name = try s.compact(c.storage, c.text(s.node.field(current, "name")));
    const part = s.node.field(current, "partition");
    if (ts.ts_node_is_null(part)) return name;
    const suffix = try s.compact(c.storage, c.text(part));
    return std.fmt.allocPrint(c.storage, "{s}:{s}", .{ name, std.mem.trimStart(u8, suffix, ":") });
}

fn currentModule(c: *Context) ![]const u8 {
    for (0..s.node.namedChildCount(c.root)) |i| {
        const child = s.node.namedChild(c.root, @intCast(i));
        if (s.node.is(child, "module_declaration")) return s.compact(c.storage, c.text(s.node.field(child, "name")));
    }
    return "";
}
