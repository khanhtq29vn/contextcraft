//! Literal local copy operands. Build context and ignore rules belong to resolution.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (!std.mem.eql(u8, kind, "copy_instruction") and !std.mem.eql(u8, kind, "add_instruction")) return;
    if (s.node.is(ts.ts_node_parent(current), "onbuild_instruction")) return;
    var paths: std.ArrayList([]const u8) = .empty;
    var excludes: std.ArrayList([]const u8) = .empty;

    for (0..s.node.namedChildCount(current)) |i| {
        const child = s.node.namedChild(current, @intCast(i));
        if (s.node.is(child, "param")) {
            const flag = c.text(child);
            if (std.mem.startsWith(u8, flag, "--from")) return;
            if (std.mem.startsWith(u8, flag, "--exclude=")) {
                const pattern = flag["--exclude=".len..];
                if (std.mem.indexOfAny(u8, pattern, "$`\\\x00") != null) return c.dynamic(current);
                try excludes.append(c.scratch, pattern);
            }
        } else if (s.node.is(child, "path")) {
            const raw = c.text(child);
            const value = if (raw.len >= 2 and (raw[0] == '\'' or raw[0] == '"')) raw[1 .. raw.len - 1] else raw;
            try paths.append(c.scratch, value);
        } else if (s.node.is(child, "json_string_array")) {
            for (0..s.node.namedChildCount(child)) |j| {
                const value = try c.literal(s.node.namedChild(child, @intCast(j))) orelse return c.dynamic(current);
                try paths.append(c.scratch, value);
            }
        }
    }
    if (paths.items.len < 2) return;

    const copy_excludes = try c.storage.dupe([]const u8, excludes.items);
    for (paths.items[0 .. paths.items.len - 1]) |raw| {
        if (std.mem.indexOfAny(u8, raw, "$`\\\x00") != null) {
            try c.dynamic(current);
            continue;
        }
        if (std.mem.startsWith(u8, raw, "<<") or std.mem.startsWith(u8, raw, "~")) continue;
        var components = std.mem.splitScalar(u8, raw, '/');
        var parent = false;
        while (components.next()) |component| parent = parent or std.mem.eql(u8, component, "..");
        if (parent) continue;
        if (std.mem.indexOf(u8, raw, "://") != null or std.mem.startsWith(u8, raw, "git@")) continue;
        const path = std.mem.trimStart(u8, raw, "/");
        try c.references.append(c.scratch, .{ .docker_copy = .{
            .name = if (path.len == 0) "." else path,
            .span = s.node.span(current),
            .excludes = copy_excludes,
        } });
    }
}
