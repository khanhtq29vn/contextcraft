//! Import, export, conditional, and part URIs are captured independently.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    var raw = c.text(current);
    const raw_string = raw.len > 1 and raw[0] == 'r';
    if (raw_string) raw = raw[1..];
    if (!raw_string and std.mem.indexOfScalar(u8, raw, '$') != null) return c.dynamic(current);
    const value = (if (raw_string) s.literalText(raw) else try s.decodeQuoted(c.storage, c.scratch, raw)) orelse return c.dynamic(current);
    try c.emit(.{ .kind = .dart, .name = value, .span = s.node.span(current), .mode = if (std.mem.indexOfScalar(u8, value, ':') == null) .file else .module });
}
