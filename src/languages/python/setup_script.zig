//! Distinguish packaging scripts from ordinary Python modules named setup.py.

const std = @import("std");
const ts = @import("tree_sitter");
const syntax = @import("../../syntax/literals.zig");
const node = syntax.node;

pub fn matches(scratch: std.mem.Allocator, source: []const u8) !bool {
    const grammar = @import("../registry.zig").get(.python).grammar() orelse return error.InvalidGrammar;
    const parser = ts.ts_parser_new() orelse return error.OutOfMemory;
    defer ts.ts_parser_delete(parser);
    if (!ts.ts_parser_set_language(parser, grammar)) return error.InvalidGrammar;

    const length = std.math.cast(u32, source.len) orelse return error.InputTooLarge;
    const tree = ts.ts_parser_parse_string(parser, null, source.ptr, length) orelse return error.ParseFailed;
    defer ts.ts_tree_delete(tree);
    var cursor = ts.ts_tree_cursor_new(ts.ts_tree_root_node(tree));
    defer ts.ts_tree_cursor_delete(&cursor);

    var bindings: std.StringHashMapUnmanaged(void) = .empty;
    var calls: std.StringHashMapUnmanaged(void) = .empty;

    walk: while (true) {
        const current = ts.ts_tree_cursor_current_node(&cursor);

        if (node.isAny(current, &.{ "import_statement", "import_from_statement" }) and !ts.ts_node_has_error(current)) {
            try collectBindings(scratch, source, current, &bindings);
        } else if (node.is(current, "call") and !ts.ts_node_has_error(current)) {
            const function = node.field(current, "function");
            if (node.isAny(function, &.{ "identifier", "attribute" })) {
                try calls.put(scratch, try syntax.compact(scratch, node.text(function, source)), {});
            }
        }

        if (ts.ts_tree_cursor_goto_first_child(&cursor)) continue;
        while (!ts.ts_tree_cursor_goto_next_sibling(&cursor)) {
            if (!ts.ts_tree_cursor_goto_parent(&cursor)) break :walk;
        }
    }

    var keys = bindings.keyIterator();
    while (keys.next()) |binding| {
        if (calls.contains(binding.*)) return true;
    }

    return false;
}

fn collectBindings(scratch: std.mem.Allocator, source: []const u8, current: ts.TSNode, bindings: *std.StringHashMapUnmanaged(void)) !void {
    const module = node.field(current, "module_name");
    if (node.is(module, "relative_import")) return;
    const prefix = try syntax.compact(scratch, node.text(module, source));

    for (0..node.namedChildCount(current)) |i| {
        const item = node.namedChild(current, @intCast(i));
        const aliased = node.is(item, "aliased_import");
        const name = if (aliased) node.field(item, "name") else item;
        if (ts.ts_node_eq(item, module) or !node.is(name, "dotted_name")) continue;

        const imported = try syntax.compact(scratch, node.text(name, source));
        const binding = if (aliased) node.text(node.field(item, "alias"), source) else imported;
        const qualified = if (prefix.len == 0) imported else try std.fmt.allocPrint(scratch, "{s}.{s}", .{ prefix, imported });

        if (isPackagingModule(qualified)) {
            try bindings.put(scratch, try std.fmt.allocPrint(scratch, "{s}.setup", .{binding}), {});
        } else if (prefix.len > 0 and std.mem.endsWith(u8, qualified, ".setup")) {
            if (isPackagingModule(qualified[0 .. qualified.len - ".setup".len])) try bindings.put(scratch, binding, {});
        }
    }
}

fn isPackagingModule(name: []const u8) bool {
    return std.mem.eql(u8, name, "setuptools") or std.mem.eql(u8, name, "distutils.core") or
        std.mem.eql(u8, name, "setuptools._distutils.core");
}
