const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const syntax = @import("../../syntax/literals.zig");

const jvm = @import("../jvm/references.zig");
const names = @import("names.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = syntax.node.kind(current);

    if (std.mem.eql(u8, kind, "package_header")) try c.define(current, .namespace, try names.scope(c, current));
    if (std.mem.eql(u8, kind, "import")) try jvm.import(names, c, current);
    if (std.mem.eql(u8, kind, "type_alias")) try jvm.defineName(names, c, current, c.text(syntax.node.field(current, "type")));
    if (std.mem.eql(u8, kind, "variable_declaration") and names.member(current)) {
        if (syntax.child(current, "identifier")) |name| try jvm.defineName(names, c, current, c.text(name));
    }
    if (syntax.node.isAny(current, &.{
        "class_declaration",
        "object_declaration",
        "function_declaration",
    })) try jvm.define(names, c, current);
}
