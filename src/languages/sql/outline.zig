//! SQL outlines keep schema declarations and operation targets without row data.

const std = @import("std");
const ts = @import("tree_sitter");
const s = @import("../../syntax/literals.zig");
const Builder = @import("../../analysis/Outline.zig").Builder;

pub fn collect(current: ts.TSNode, source: []const u8, scratch: std.mem.Allocator, outline: *Builder) !void {
    const kind = s.node.kind(current);
    if (std.mem.eql(u8, kind, "comment")) {
        if (topLevel(current)) try outline.documentation.append(scratch, s.node.span(current));
        return;
    }

    const parent = ts.ts_node_parent(current);
    if (std.mem.eql(u8, kind, "statement")) {
        if (!topLevel(current)) return;
        if (s.child(current, "delete")) |operation| {
            const from = s.child(current, "from") orelse return;
            const target = s.child(from, "object_reference") orelse return;
            try header(outline, scratch, source, operation, ts.ts_node_end_byte(target));
        } else if (s.child(current, "keyword_merge") orelse s.child(current, "keyword_copy")) |operation| {
            const target = s.child(current, "object_reference") orelse return;
            try header(outline, scratch, source, operation, ts.ts_node_end_byte(target));
        }
        return;
    }
    if (!s.node.is(parent, "statement")) return;

    const declaration = std.mem.startsWith(u8, kind, "create_") or
        std.mem.startsWith(u8, kind, "alter_") or std.mem.startsWith(u8, kind, "drop_");
    const operation = s.node.isAny(current, &.{ "select", "insert", "update" });
    const access = s.node.isAny(current, &.{ "grant_statement", "revoke_statement", "refresh_materialized_view" });
    if (!declaration and !operation and !access and !std.mem.eql(u8, kind, "comment_statement")) return;
    if (!topLevel(current)) return;

    if (std.mem.eql(u8, kind, "comment_statement")) {
        try outline.extras.append(scratch, s.node.span(current));
    } else if (std.mem.eql(u8, kind, "select")) {
        const keyword = s.child(current, "keyword_select") orelse return;
        try header(outline, scratch, source, keyword, ts.ts_node_end_byte(keyword));
    } else if (std.mem.eql(u8, kind, "insert") or std.mem.eql(u8, kind, "update")) {
        const target = s.child(current, if (std.mem.eql(u8, kind, "insert")) "object_reference" else "relation") orelse return;
        try header(outline, scratch, source, current, ts.ts_node_end_byte(target));
    } else {
        var end: usize = ts.ts_node_end_byte(current);
        const query = s.child(current, "create_query") orelse s.child(current, "select");
        if (query) |body| {
            const start = if (s.child(current, "keyword_as")) |keyword| ts.ts_node_start_byte(keyword) else ts.ts_node_start_byte(body);
            end = start;
            if (s.node.isAny(current, &.{ "create_view", "create_materialized_view" })) {
                try outline.extras.append(scratch, .{ .start = start, .end = ts.ts_node_end_byte(body) });
            }
        }

        // Routine options may precede AS. Keep arguments and return types only.
        if (s.node.isAny(current, &.{ "create_function", "create_procedure" })) {
            var i: u32 = 0;
            while (i < ts.ts_node_named_child_count(current)) : (i += 1) {
                const child = ts.ts_node_named_child(current, i);
                if (s.node.isAny(child, &.{
                    "function_body",       "procedure_body",     "function_language",
                    "function_cost",       "function_leakproof", "function_rows",
                    "function_safety",     "function_security",  "function_set",
                    "function_strictness", "function_support",   "function_volatility",
                })) end = @min(end, ts.ts_node_start_byte(child));
            }
        }
        try header(outline, scratch, source, current, end);
    }
}

fn header(outline: *Builder, scratch: std.mem.Allocator, source: []const u8, first: ts.TSNode, last: usize) !void {
    const start = ts.ts_node_start_byte(first);
    var end = last;
    while (end > start and std.ascii.isWhitespace(source[end - 1])) end -= 1;
    if (end > start) try outline.signatures.append(scratch, .{ .start = start, .end = end });
}

fn topLevel(current: ts.TSNode) bool {
    var parent = ts.ts_node_parent(current);
    while (!ts.ts_node_is_null(parent)) : (parent = ts.ts_node_parent(parent)) {
        if (s.node.isAny(parent, &.{ "function_body", "procedure_body", "create_query", "cte", "subquery" })) return false;
        if (s.node.is(parent, "program")) return true;
    }
    return false;
}
