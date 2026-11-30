//! Zig declaration headers require ancestor and initializer inspection.

const std = @import("std");
const ts = @import("tree_sitter");
const node = @import("../../syntax/node.zig");
const Builder = @import("../../analysis/Outline.zig").Builder;

pub fn collect(current: ts.TSNode, source: []const u8, allocator: std.mem.Allocator, outline: *Builder) !void {
    const function = node.is(current, "function_declaration");
    const test_decl = node.is(current, "test_declaration");
    const variable = node.is(current, "variable_declaration");
    const field = node.is(current, "container_field");

    if (!function and !test_decl and !variable and !field and !node.is(current, "using_namespace_declaration")) return;

    var parent = ts.ts_node_parent(current);

    while (!ts.ts_node_is_null(parent)) : (parent = ts.ts_node_parent(parent)) {
        if (node.is(parent, "block")) return;
    }

    var range = node.span(current);
    if (function) {
        const body = node.field(current, "body");
        if (!ts.ts_node_is_null(body)) range.end = node.span(body).start;
    } else if (test_decl) {
        for (0..ts.ts_node_named_child_count(current)) |i| {
            const child = ts.ts_node_named_child(current, @intCast(i));
            if (node.is(child, "block")) range.end = node.span(child).start;
        }
    } else if (variable or field) {
        for (0..ts.ts_node_child_count(current)) |i| {
            const child = ts.ts_node_child(current, @intCast(i));
            if (!node.is(child, "=")) continue;
            range.end = node.span(child).start;
            if (field) break;

            var value = ts.ts_node_next_named_sibling(child);

            while (node.is(value, "comment")) value = ts.ts_node_next_named_sibling(value);
            if (ts.ts_node_is_null(value)) break;

            if (isImport(value, source)) {
                try outline.imports.append(allocator, node.span(current));
                return;
            }

            if (node.is(value, "struct_declaration") or node.is(value, "enum_declaration") or
                node.is(value, "union_declaration") or node.is(value, "opaque_declaration"))
            {
                for (0..ts.ts_node_child_count(value)) |j| {
                    const part = ts.ts_node_child(value, @intCast(j));
                    if (node.is(part, "{")) {
                        range.end = node.span(part).start;
                        break;
                    }
                }
            } else if (node.is(value, "integer") or node.is(value, "float") or node.is(value, "boolean") or
                node.is(value, "identifier") or node.is(value, "builtin_type"))
            {
                range.end = node.span(current).end;
            }

            break;
        }
    }

    if (range.valid(source)) try outline.signatures.append(allocator, range);
}

fn isImport(value: ts.TSNode, source: []const u8) bool {
    if (!node.is(value, "builtin_function")) return false;

    for (0..ts.ts_node_named_child_count(value)) |i| {
        const child = ts.ts_node_named_child(value, @intCast(i));
        if (node.is(child, "builtin_identifier")) return std.mem.eql(u8, node.text(child, source), "@import");
    }

    return false;
}
