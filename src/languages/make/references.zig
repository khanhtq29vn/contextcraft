const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "include_directive")) {
        const names = s.node.field(current, "filenames");

        for (0..s.node.namedChildCount(names)) |i| {
            const value = c.text(s.node.namedChild(names, @intCast(i)));
            if (std.mem.indexOfAny(u8, value, "$(){}") != null) {
                try c.dynamic(current);
                continue;
            }

            try c.emit(.{ .kind = .make, .name = value, .span = s.node.span(current), .mode = if (std.mem.indexOfAny(u8, value, "*?[") != null) .glob else .file });
        }
    } else if (std.mem.eql(u8, kind, "rule")) {
        const targets = s.child(current, "targets") orelse return;

        for (0..s.node.namedChildCount(targets)) |i| {
            const value = c.text(s.node.namedChild(targets, @intCast(i)));
            if (std.mem.indexOfAny(u8, value, "$%*?()") == null) try c.define(current, .target, value);
        }

        for ([_][]const u8{ "normal", "order_only" }) |field| {
            const prerequisites = s.node.field(current, field);

            for (0..s.node.namedChildCount(prerequisites)) |i| {
                const value = c.text(s.node.namedChild(prerequisites, @intCast(i)));
                if (std.mem.indexOfAny(u8, value, "$%*?()") != null) {
                    try c.dynamic(current);
                    continue;
                }

                try c.emit(.{ .kind = .make, .name = value, .span = s.node.span(current), .mode = .target });
            }
        }
    }
}
