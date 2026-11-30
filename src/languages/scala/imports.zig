//! Individual Scala import selectors and exclusions retain their own references.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");
const names = @import("names.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    var parts: std.ArrayList([]const u8) = .empty;
    var emitted = false;

    for (0..ts.ts_node_child_count(current)) |i| {
        const child = ts.ts_node_child(current, @intCast(i));
        const kind = s.node.kind(child);
        if (std.mem.eql(u8, c.text(child), ",")) {
            if (!emitted) try emit(c, current, parts.items, null, false, &.{});
            parts.clearRetainingCapacity();
            emitted = false;
        } else if (s.node.is(child, "namespace_selectors")) {
            var exclusions: std.ArrayList([]const u8) = .empty;
            for (0..s.node.namedChildCount(child)) |j| {
                const selector = s.node.namedChild(child, @intCast(j));
                if (hidden(c, selector)) try exclusions.append(c.scratch, c.text(s.node.field(selector, "name")));
            }
            const excluded = try c.storage.dupe([]const u8, exclusions.items);

            for (0..s.node.namedChildCount(child)) |j| {
                try selectorImport(c, current, parts.items, s.node.namedChild(child, @intCast(j)), excluded);
            }
            emitted = true;
        } else if (std.mem.eql(u8, kind, "namespace_wildcard") or std.mem.eql(u8, kind, "as_renamed_identifier") or std.mem.eql(u8, kind, "arrow_renamed_identifier")) {
            try selectorImport(c, current, parts.items, child, &.{});
            emitted = true;
        } else if (std.mem.eql(u8, kind, "identifier") or std.mem.eql(u8, kind, "operator_identifier")) {
            try parts.append(c.scratch, names.unquote(c.text(child)));
        }
    }

    if (!emitted) try emit(c, current, parts.items, null, false, &.{});
}

fn hidden(c: *Context, selector: ts.TSNode) bool {
    return std.mem.eql(u8, c.text(s.node.field(selector, "alias")), "_");
}

fn selectorImport(c: *Context, origin: ts.TSNode, prefix: []const []const u8, selector: ts.TSNode, exclusions: []const []const u8) !void {
    if (hidden(c, selector)) return;
    if (s.node.is(selector, "namespace_wildcard")) {
        const given = std.mem.startsWith(u8, c.text(selector), "given");
        try emit(c, origin, prefix, if (given) "given" else null, true, exclusions);
    } else {
        const name = s.node.field(selector, "name");
        try emit(c, origin, prefix, names.unquote(if (ts.ts_node_is_null(name)) c.text(selector) else c.text(name)), false, &.{});
    }
}

fn emit(c: *Context, origin: ts.TSNode, prefix: []const []const u8, member: ?[]const u8, namespace: bool, exclusions: []const []const u8) !void {
    if (prefix.len == 0 and member == null) return;
    const base = try std.mem.join(c.storage, ".", prefix);
    const name = if (member) |value| (if (base.len == 0) value else try std.fmt.allocPrint(c.storage, "{s}.{s}", .{ base, value })) else base;
    try c.emit(.{ .kind = .jvm, .name = name, .scope = try names.scope(c, origin), .span = s.node.span(origin), .mode = if (namespace) .namespace else .symbol, .members = exclusions });
}
