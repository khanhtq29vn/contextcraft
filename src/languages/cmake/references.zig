const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (!std.mem.eql(u8, kind, "normal_command")) return;
    const function = s.child(current, "identifier") orelse return;
    const name = c.text(function);
    const args = s.child(current, "argument_list") orelse return;
    const count = s.node.namedChildCount(args);
    if (count == 0) return;
    if (std.ascii.eqlIgnoreCase(name, "include") or std.ascii.eqlIgnoreCase(name, "add_subdirectory")) {
        const path = try argument(c, s.node.namedChild(args, 0)) orelse return c.dynamic(current);
        try c.emit(.{ .kind = .cmake, .name = path, .span = s.node.span(current), .mode = if (std.ascii.eqlIgnoreCase(name, "add_subdirectory")) .module else .file });
    } else if (std.ascii.eqlIgnoreCase(name, "add_library") or std.ascii.eqlIgnoreCase(name, "add_executable") or std.ascii.eqlIgnoreCase(name, "add_custom_target")) {
        const target = try argument(c, s.node.namedChild(args, 0)) orelse return c.dynamic(current);
        try c.define(current, .target, target);

        for (1..count) |i| {
            const path = try argument(c, s.node.namedChild(args, @intCast(i))) orelse continue;
            if (std.mem.indexOfScalar(u8, path, '.') != null) try c.emit(.{ .kind = .asset, .name = path, .span = s.node.span(current), .mode = .file, .alias = target });
        }
    } else if (std.ascii.eqlIgnoreCase(name, "target_sources")) {
        const target = try argument(c, s.node.namedChild(args, 0)) orelse return c.dynamic(current);
        var files = true;
        for (1..count) |i| {
            const value = try argument(c, s.node.namedChild(args, @intCast(i))) orelse {
                try c.dynamic(current);
                continue;
            };
            if (std.mem.eql(u8, value, "FILE_SET") or std.mem.eql(u8, value, "TYPE") or std.mem.eql(u8, value, "BASE_DIRS")) {
                files = false;
                continue;
            }
            if (std.mem.eql(u8, value, "FILES")) {
                files = true;
                continue;
            }
            if (std.mem.eql(u8, value, "PUBLIC") or std.mem.eql(u8, value, "PRIVATE") or std.mem.eql(u8, value, "INTERFACE")) {
                files = true;
                continue;
            }
            if (files) try c.emit(.{ .kind = .asset, .name = value, .span = s.node.span(current), .mode = .file, .alias = target });
        }
    } else if (std.ascii.eqlIgnoreCase(name, "target_link_libraries")) {
        const target = try argument(c, s.node.namedChild(args, 0)) orelse return;

        for (1..count) |i| {
            const dependency = try argument(c, s.node.namedChild(args, @intCast(i))) orelse continue;
            if (std.mem.eql(u8, dependency, "PUBLIC") or std.mem.eql(u8, dependency, "PRIVATE") or std.mem.eql(u8, dependency, "INTERFACE") or std.mem.startsWith(u8, dependency, "-")) continue;
            try c.emit(.{ .kind = .cmake, .name = dependency, .span = s.node.span(current), .mode = .target, .alias = target });
        }
    }
}

pub fn argument(c: *Context, current: ts.TSNode) !?[]const u8 {
    const value = (try c.literal(current)) orelse c.text(current);
    if (value.len == 0 or std.mem.indexOfAny(u8, value, "$\x00") != null) return null;

    return value;
}
