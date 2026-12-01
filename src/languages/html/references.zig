const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (!std.mem.eql(u8, kind, "attribute")) return;
    const name = s.child(current, "attribute_name") orelse return;
    const key = c.text(name);
    if (std.ascii.eqlIgnoreCase(key, "style")) {
        const value = s.child(current, "quoted_attribute_value") orelse s.child(current, "attribute_value") orelse return;
        const content = s.child(value, "attribute_value") orelse value;
        try @import("../css/inline.zig").collect(c, current, c.text(content));
        return;
    }
    if (!std.ascii.eqlIgnoreCase(key, "src") and !std.ascii.eqlIgnoreCase(key, "href") and !std.ascii.eqlIgnoreCase(key, "poster") and !std.ascii.eqlIgnoreCase(key, "srcset")) return;
    const value = s.child(current, "quoted_attribute_value") orelse s.child(current, "attribute_value") orelse return;
    const raw = (try c.literal(value)) orelse c.text(value);
    if (std.mem.indexOfAny(u8, raw, "{}$\x00") != null) return c.dynamic(current);
    if (std.ascii.eqlIgnoreCase(key, "srcset")) {
        var parts = std.mem.splitScalar(u8, raw, ',');

        while (parts.next()) |part| {
            var words = std.mem.tokenizeAny(u8, part, " \t\r\n");
            if (words.next()) |path| try c.emit(.{ .kind = .asset, .name = path, .span = s.node.span(current), .mode = .file });
        }
    } else try c.emit(.{ .kind = .asset, .name = raw, .span = s.node.span(current), .mode = .file });
}
