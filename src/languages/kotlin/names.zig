//! Package names and enclosing declarations for Kotlin.

const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const node = @import("../../syntax/node.zig");
const qualification = @import("../../syntax/qualification.zig");

pub fn scope(c: *Context, _: ts.TSNode) ![]const u8 {
    if (c.file_namespace) |cached| return cached;

    for (0..node.namedChildCount(c.root)) |i| {
        const declaration = node.namedChild(c.root, @intCast(i));
        if (!node.is(declaration, "package_header")) continue;

        for (0..node.namedChildCount(declaration)) |j| {
            const part = node.namedChild(declaration, @intCast(j));
            if (!node.is(part, "annotation") and !node.is(part, "modifiers")) {
                const name = c.text(part);
                c.file_namespace = name;
                return name;
            }
        }
    }

    c.file_namespace = "";
    return "";
}

pub fn qualified(c: *Context, current: ts.TSNode, local: []const u8) ![]const u8 {
    return qualification.qualified(current, unquote(local), .{
        .storage = c.storage,
        .scratch = c.scratch,
        .source = c.source,
        .prefix = try scope(c, current),
    }, enclosingName);
}

fn enclosingName(current: ts.TSNode, source: []const u8) []const u8 {
    if (!node.isAny(current, &.{ "class_declaration", "object_declaration" })) return "";

    return unquote(node.text(node.field(current, "name"), source));
}

pub fn member(current: ts.TSNode) bool {
    return !node.hasAncestor(current, &.{ "function_declaration", "lambda_literal", "anonymous_function", "secondary_constructor" });
}

pub fn unquote(name: []const u8) []const u8 {
    return if (name.len >= 2 and name[0] == '`' and name[name.len - 1] == '`') name[1 .. name.len - 1] else name;
}
