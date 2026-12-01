const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "import")) {
        try c.file(current, .protobuf, s.node.field(current, "path"));
    } else if (std.mem.eql(u8, kind, "package")) {
        if (s.child(current, "full_ident")) |name| try c.define(current, .namespace, c.text(name));
    } else if (std.mem.eql(u8, kind, "message") or std.mem.eql(u8, kind, "enum")) {
        if (s.node.namedChildCount(current) != 0) try c.define(current, .symbol, c.text(s.node.namedChild(current, 0)));
    }
}
