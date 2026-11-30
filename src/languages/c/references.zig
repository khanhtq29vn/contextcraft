//! Syntax extraction only. No file lookup or project discovery occurs here.

const ts = @import("tree_sitter");
const node = @import("../../syntax/node.zig");
const Reference = @import("../../analysis/references.zig").Reference;

const Context = @import("../../analysis/ReferenceContext.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    if (ts.ts_node_has_error(current)) return;
    if (extract(current, c.source)) |reference| try c.references.append(c.scratch, reference);
}

fn extract(current: ts.TSNode, source: []const u8) ?Reference {
    if (!node.is(current, "preproc_include")) return null;
    const raw = node.text(node.field(current, "path"), source);
    if (raw.len > 2 and raw[0] == '<' and raw[raw.len - 1] == '>') {
        return .{ .c_system_include = .{ .path = raw[1 .. raw.len - 1], .span = node.span(current) } };
    }

    const path = node.quoted(raw) orelse
        return .{ .dynamic = node.span(current) };

    return .{ .c_include = .{ .path = path, .span = node.span(current) } };
}
