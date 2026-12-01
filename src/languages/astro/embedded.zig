const std = @import("std");
const ts = @import("tree_sitter");
const Segment = @import("../embedded.zig").Segment;
const node = @import("../../syntax/node.zig");

pub fn segment(current: ts.TSNode, name: []const u8, source: []const u8) ?Segment {
    if (@import("../html/embedded.zig").segment(current, name, source)) |value| return value;
    if (std.mem.eql(u8, name, "embedded.frontmatter") or std.mem.eql(u8, name, "embedded.expression")) return .{ .language = .typescript, .span = node.span(current) };

    if (std.mem.eql(u8, name, "embedded.template")) {
        var parent = ts.ts_node_parent(current);
        while (!ts.ts_node_is_null(parent)) : (parent = ts.ts_node_parent(parent)) {
            if (node.is(parent, "html_interpolation")) return null;
        }
        var span = node.span(current);
        if (span.end - span.start <= 2) return null;
        span.start += 1;
        span.end -= 1;

        return .{ .language = .tsx, .span = span };
    }

    return null;
}
