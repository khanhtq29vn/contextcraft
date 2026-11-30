//! COPY and local ADD sources use the scanned repository as the build context.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (!std.mem.eql(u8, kind, "copy_instruction") and !std.mem.eql(u8, kind, "add_instruction")) return;
    var paths: std.ArrayList([]const u8) = .empty;

    for (0..s.node.namedChildCount(current)) |i| {
        const child = s.node.namedChild(current, @intCast(i));
        if (s.node.is(child, "param")) {
            if (std.mem.startsWith(u8, c.text(child), "--from")) return;
        } else if (s.node.is(child, "path")) {
            try paths.append(c.scratch, c.text(child));
        } else if (s.node.is(child, "json_string_array")) {
            for (0..s.node.namedChildCount(child)) |j| {
                const value = try c.literal(s.node.namedChild(child, @intCast(j))) orelse return c.dynamic(current);
                try paths.append(c.scratch, value);
            }
        }
    }
    if (paths.items.len < 2) return;

    for (paths.items[0 .. paths.items.len - 1]) |raw| {
        if (std.mem.indexOfAny(u8, raw, "$`\\\x00") != null) {
            try c.dynamic(current);
            continue;
        }
        if (std.mem.indexOf(u8, raw, "://") != null or std.mem.startsWith(u8, raw, "git@")) continue;
        const path = std.mem.trimStart(u8, raw, "/");
        try c.emit(.{ .kind = .asset, .name = if (path.len == 0) "." else path, .span = s.node.span(current), .mode = .glob, .include_hidden = true, .repository_relative = true });
    }
}
