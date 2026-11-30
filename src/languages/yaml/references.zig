const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "tag") and std.mem.eql(u8, c.text(current), "!include")) {
        try yamlValues(c, current, ts.ts_node_parent(current), 0);
        return;
    }
    if (!std.mem.eql(u8, kind, "block_mapping_pair") and !std.mem.eql(u8, kind, "flow_pair")) return;
    const key = std.mem.trim(u8, c.text(s.node.field(current, "key")), " \t\"'");

    if (std.mem.eql(u8, key, "uses")) {
        const value_node = s.node.field(current, "value");
        const value = std.mem.trim(u8, c.text(value_node), " \t\r\n\"'");
        if (std.mem.startsWith(u8, value, "./") and std.mem.indexOfAny(u8, value, "${}\x00") == null) {
            try c.emit(.{ .kind = .yaml, .name = value[2..], .span = s.node.span(current), .mode = .module, .repository_relative = true });
        }
        return;
    }

    for ([_][]const u8{ "include", "include_tasks", "import_tasks", "import_playbook", "resources", "patchesStrategicMerge" }) |known| {
        if (std.mem.eql(u8, key, known)) {
            try yamlValues(c, current, s.node.field(current, "value"), 0);
            break;
        }
    }
}

fn yamlValues(c: *Context, origin: ts.TSNode, current: ts.TSNode, depth: usize) !void {
    if (depth > 8) return;
    const kind = s.node.kind(current);
    if (std.mem.eql(u8, kind, "string_scalar") or std.mem.eql(u8, kind, "single_quote_scalar") or std.mem.eql(u8, kind, "double_quote_scalar")) {
        const value = (try c.literal(current)) orelse c.text(current);
        if (std.mem.indexOfAny(u8, value, "${}\x00") != null) return c.dynamic(origin);
        try c.emit(.{ .kind = .yaml, .name = value, .span = s.node.span(origin), .mode = .file });
        return;
    }

    for (0..s.node.namedChildCount(current)) |i| try yamlValues(c, origin, s.node.namedChild(current, @intCast(i)), depth + 1);
}
