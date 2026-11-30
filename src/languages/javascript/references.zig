const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const refs = @import("../../analysis/references.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    const kind = s.node.kind(current);

    if (std.mem.eql(u8, kind, "import_statement") or std.mem.eql(u8, kind, "export_statement")) {
        const source = s.node.field(current, "source");
        if (!ts.ts_node_is_null(source)) {
            const name = try c.literal(source) orelse return c.dynamic(current);
            var bindings: std.ArrayList(refs.Binding) = .empty;
            try collectBindings(c, current, &bindings, 0);
            try emit(c, .{ .kind = .javascript, .name = name, .span = s.node.span(current), .bindings = try c.storage.dupe(refs.Binding, bindings.items) });
        }
    } else if (std.mem.eql(u8, kind, "call_expression")) {
        const function = s.node.field(current, "function");
        const name = c.text(function);
        if (!std.mem.eql(u8, name, "require") and !std.mem.eql(u8, name, "import") and !std.mem.eql(u8, name, "require.resolve")) return;
        const args = s.node.field(current, "arguments");
        if (s.node.namedChildCount(args) == 0) return c.dynamic(current);
        const argument = s.node.namedChild(args, 0);
        const path = try c.literal(argument) orelse return c.dynamic(current);
        var alias: ?[]const u8 = null;
        const parent = ts.ts_node_parent(current);
        if (s.node.is(parent, "variable_declarator")) {
            const id = s.node.field(parent, "name");
            if (s.node.is(id, "identifier")) alias = c.text(id);
        }

        try emit(c, .{ .kind = .javascript, .name = path, .span = s.node.span(current), .alias = alias, .commonjs = !std.mem.eql(u8, name, "import") });
    } else if (std.mem.eql(u8, kind, "import_require_clause")) {
        if (s.node.firstMatching(current, &.{"string"}, 5)) |value| {
            const path = try c.literal(value) orelse return c.dynamic(current);
            try emit(c, .{ .kind = .javascript, .name = path, .span = s.node.span(current), .commonjs = true });
        }
    }

    if (std.mem.eql(u8, kind, "function_declaration") or std.mem.eql(u8, kind, "class_declaration") or std.mem.eql(u8, kind, "interface_declaration") or std.mem.eql(u8, kind, "type_alias_declaration") or std.mem.eql(u8, kind, "enum_declaration") or std.mem.eql(u8, kind, "variable_declarator")) {
        const name = s.node.field(current, "name");
        if (s.node.is(name, "identifier") or s.node.is(name, "type_identifier")) try c.define(current, .symbol, c.text(name));
    }
}

fn collectBindings(c: *Context, current: ts.TSNode, out: *std.ArrayList(refs.Binding), depth: usize) !void {
    if (depth >= 6) return;
    const kind = s.node.kind(current);
    if (std.mem.eql(u8, kind, "import_specifier")) {
        const name = s.node.field(current, "name");
        const alias = s.node.field(current, "alias");
        try out.append(c.scratch, .{ .imported = c.text(name), .local = if (ts.ts_node_is_null(alias)) c.text(name) else c.text(alias) });
        return;
    }

    if (std.mem.eql(u8, kind, "identifier")) {
        const parent = ts.ts_node_parent(current);
        if (s.node.is(parent, "import_clause")) try out.append(c.scratch, .{ .local = c.text(current), .imported = "default" });
        if (s.node.is(parent, "namespace_import")) try out.append(c.scratch, .{ .local = c.text(current), .imported = "*" });
        return;
    }

    for (0..s.node.namedChildCount(current)) |i| try collectBindings(c, s.node.namedChild(current, @intCast(i)), out, depth + 1);
}

fn emit(c: *Context, value: refs.ModuleImport) !void {
    var reference = value;
    reference.typed = c.language == .typescript or c.language == .tsx;
    try c.emit(reference);
}
