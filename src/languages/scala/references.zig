//! Scala imports retain individual selectors and lexical package scopes.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");
const jvm = @import("../jvm/references.zig");
const names = @import("names.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "import_declaration") or std.mem.eql(u8, kind, "export_declaration")) {
        try @import("imports.zig").collect(c, current);
    } else if (std.mem.eql(u8, kind, "package_clause")) {
        const prefix = try names.scope(c, current);
        const name = c.text(s.node.field(current, "name"));
        const qualified = if (!ts.ts_node_is_null(s.node.field(current, "body")))
            prefix
        else if (prefix.len == 0)
            name
        else
            try std.fmt.allocPrint(c.storage, "{s}.{s}", .{ prefix, name });

        try c.define(current, .namespace, qualified);
    } else if (s.node.isAny(current, &.{
        "class_definition",
        "enum_definition",
        "object_definition",
        "trait_definition",
        "type_definition",
        "function_definition",
        "function_declaration",
        "package_object",
    })) {
        try jvm.define(names, c, current);
    } else if (std.mem.eql(u8, kind, "val_definition") or std.mem.eql(u8, kind, "var_definition")) {
        if (names.member(current)) try bindings(c, current, s.node.field(current, "pattern"));
    } else if (std.mem.eql(u8, kind, "given_definition")) {
        if (!names.member(current)) return;
        try jvm.define(names, c, current);
        try jvm.defineName(names, c, current, "given");
    }
}

fn bindings(c: *Context, declaration: ts.TSNode, pattern: ts.TSNode) !void {
    if (s.node.is(pattern, "identifier") or s.node.is(pattern, "operator_identifier")) {
        try jvm.defineName(names, c, declaration, c.text(pattern));
    } else if (s.node.is(pattern, "identifiers")) {
        for (0..s.node.namedChildCount(pattern)) |i| try jvm.defineName(names, c, declaration, c.text(s.node.namedChild(pattern, @intCast(i))));
    }
}
