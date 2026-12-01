const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    if (s.node.isAny(current, &.{ "create_table", "create_view", "create_materialized_view" })) {
        if (s.child(current, "object_reference")) |name| try c.define(current, .relation, try normalize(c.storage, c.text(name)));
        return;
    }
    if (!s.node.is(current, "object_reference")) return;
    const parent = ts.ts_node_parent(current);
    const previous = ts.ts_node_prev_named_sibling(current);
    const relation = s.node.isAny(parent, &.{
        "relation",   "insert",    "from",                    "alter_table",            "drop_table",
        "alter_view", "drop_view", "alter_materialized_view", "drop_materialized_view",
    });
    const referenced = !ts.ts_node_is_null(previous) and s.node.isAny(previous, &.{ "keyword_references", "keyword_on" });
    if (!relation and !referenced) return;

    const name = try normalize(c.storage, c.text(current));
    if (try cteAlias(c, current, name)) return;
    try c.emit(.{ .kind = .sql, .name = name, .span = s.node.span(current), .mode = .symbol });
}

/// CTE names belong to their statement, including nested and recursive queries.
fn cteAlias(c: *Context, current: ts.TSNode, name: []const u8) !bool {
    if (!ts.ts_node_is_null(s.node.field(current, "schema")) or !ts.ts_node_is_null(s.node.field(current, "database"))) return false;
    var scope = ts.ts_node_parent(current);

    while (!ts.ts_node_is_null(scope)) : (scope = ts.ts_node_parent(scope)) {
        if (!s.node.isAny(scope, &.{ "statement", "insert" })) continue;
        const recursive = s.child(scope, "keyword_recursive") != null;
        var i: u32 = 0;

        while (i < ts.ts_node_named_child_count(scope)) : (i += 1) {
            const child = ts.ts_node_named_child(scope, i);
            if (!s.node.is(child, "cte")) continue;
            if (!recursive and ts.ts_node_end_byte(child) > ts.ts_node_start_byte(current)) continue;
            const alias = s.child(child, "identifier") orelse continue;
            if (std.mem.eql(u8, name, try normalize(c.scratch, c.text(alias)))) return true;
        }
    }
    return false;
}

fn normalize(storage: std.mem.Allocator, raw: []const u8) ![]const u8 {
    var name: std.ArrayList(u8) = .empty;
    var quoted = false;
    var i: usize = 0;

    while (i < raw.len) : (i += 1) {
        const byte = raw[i];
        if (byte == '"') {
            if (quoted and i + 1 < raw.len and raw[i + 1] == '"') {
                try name.append(storage, '"');
                i += 1;
            } else quoted = !quoted;
        } else if (quoted or !std.ascii.isWhitespace(byte)) try name.append(storage, if (quoted) byte else std.ascii.toLower(byte));
    }

    return name.toOwnedSlice(storage);
}
