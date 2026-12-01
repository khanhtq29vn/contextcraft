const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const node = @import("../../syntax/node.zig");

const jvm = @import("../jvm/references.zig");
const names = @import("names.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = node.kind(current);

    if (std.mem.eql(u8, kind, "package_declaration")) try c.define(current, .namespace, try names.scope(c, current));
    if (std.mem.eql(u8, kind, "import_declaration")) try jvm.import(names, c, current);
    if (node.isAny(current, &.{
        "class_declaration",
        "interface_declaration",
        "enum_declaration",
        "record_declaration",
        "method_declaration",
        "variable_declarator",
    })) try jvm.define(names, c, current);
}
