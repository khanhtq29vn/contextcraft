const std = @import("std");
const ts = @import("tree_sitter");
const Segment = @import("../embedded.zig").Segment;
const node = @import("../../syntax/node.zig");

pub fn segment(current: ts.TSNode, name: []const u8, source: []const u8) ?Segment {
    if (@import("../html/embedded.zig").segment(current, name, source)) |value| return value;

    if (!std.mem.eql(u8, name, "embedded.expression") and !std.mem.eql(u8, name, "embedded.directive")) return null;
    var expression = node.span(current);
    if (std.mem.eql(u8, name, "embedded.directive")) {
        const text = source[expression.start..expression.end];
        if (std.mem.indexOf(u8, text, " in ") orelse std.mem.indexOf(u8, text, " of ")) |offset| expression.start += offset + 4;
    }

    return .{ .language = .typescript, .span = expression };
}
