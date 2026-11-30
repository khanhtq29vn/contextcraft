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
    if (!node.is(current, "import_declaration")) return null;
    const raw = node.text(current, source);
    var words = std.mem.tokenizeAny(u8, raw, " \t\r\n;");

    while (words.next()) |word| {
        if (!std.mem.eql(u8, word, "import")) continue;
        var name = words.next() orelse return null;
        const kinds = [_][]const u8{ "typealias", "struct", "class", "enum", "protocol", "let", "var", "func" };

        for (kinds) |kind| {
            if (std.mem.eql(u8, name, kind)) {
                name = words.next() orelse return null;
                break;
            }
        }

        const end = std.mem.indexOfScalar(u8, name, '.') orelse name.len;

        return .{ .swift_module = .{ .name = name[0..end], .span = node.span(current) } };
    }

    return null;
}
