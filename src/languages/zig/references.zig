//! Syntax extraction only. No file lookup or project discovery occurs here.

const std = @import("std");
const ts = @import("tree_sitter");
const node = @import("../../syntax/node.zig");
const Reference = @import("../../analysis/references.zig").Reference;

const Context = @import("../../analysis/ReferenceContext.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    if (ts.ts_node_has_error(current)) return;
    if (extract(current, c.source)) |reference| try c.references.append(c.scratch, reference);
}

fn extract(current: ts.TSNode, source: []const u8) ?Reference {
    if (!node.is(current, "builtin_function")) return null;
    var name: []const u8 = "";
    var arguments: ?ts.TSNode = null;

    for (0..node.namedChildCount(current)) |i| {
        const child = node.namedChild(current, @intCast(i));
        if (node.is(child, "builtin_identifier")) name = node.text(child, source);
        if (node.is(child, "arguments")) arguments = child;
    }

    if (!std.mem.eql(u8, name, "@import") and !std.mem.eql(u8, name, "@embedFile")) return null;
    const location = node.span(current);
    const args = arguments orelse return .{ .dynamic = location };
    var value: ?ts.TSNode = null;

    for (0..node.namedChildCount(args)) |i| {
        const child = node.namedChild(args, @intCast(i));
        if (node.is(child, "comment")) continue;
        if (value != null) return .{ .dynamic = location };
        value = child;
    }

    const argument = value orelse return .{ .dynamic = location };
    if (!node.is(argument, "string")) return .{ .dynamic = location };
    const path = node.quoted(node.text(argument, source)) orelse
        return .{ .dynamic = location };

    if (std.mem.eql(u8, name, "@import") and !std.mem.endsWith(u8, path, ".zig")) {
        return .{ .zig_module = .{ .name = path, .span = location } };
    }

    return .{ .relative_file = .{ .path = path, .span = location } };
}
