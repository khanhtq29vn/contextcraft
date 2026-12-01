//! Static script and module references, including literal module manifest entries.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const s = @import("../../syntax/literals.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    if (s.node.is(current, "hash_entry")) {
        const key = s.child(current, "key_expression") orelse return;
        const raw = c.text(key);
        const name = if (raw.len >= 2 and (raw[0] == '\'' or raw[0] == '"')) raw[1 .. raw.len - 1] else raw;
        var known = false;

        for ([_][]const u8{ "RootModule", "ModuleToProcess", "NestedModules", "ScriptsToProcess", "RequiredModules", "RequiredAssemblies" }) |entry| {
            known = known or std.ascii.eqlIgnoreCase(name, entry);
        }

        if (std.ascii.eqlIgnoreCase(name, "ModuleName")) {
            var parent = ts.ts_node_parent(current);
            while (!ts.ts_node_is_null(parent)) : (parent = ts.ts_node_parent(parent)) {
                if (!s.node.is(parent, "hash_entry")) continue;
                const parent_key = s.child(parent, "key_expression") orelse continue;
                const parent_name = std.mem.trim(u8, c.text(parent_key), "\"'");
                if (std.ascii.eqlIgnoreCase(parent_name, "RequiredModules") or std.ascii.eqlIgnoreCase(parent_name, "NestedModules")) known = true;
            }
        }
        if (!known) return;
        for (0..s.node.namedChildCount(current)) |i| {
            const child = s.node.namedChild(current, @intCast(i));
            if (!s.node.is(child, "key_expression")) try manifest(c, current, child, 0);
        }
        return;
    }

    const name_node = s.node.field(current, "command_name");
    const operator = s.child(current, "command_invokation_operator");
    if (operator != null and std.mem.eql(u8, c.text(operator.?), ".")) {
        try emit(c, current, c.text(name_node), .file);
        return;
    }
    const name = c.text(name_node);
    if (!std.ascii.eqlIgnoreCase(name, "Import-Module") and !std.ascii.eqlIgnoreCase(name, "ipmo")) return;
    const arguments = s.node.field(current, "command_elements");

    for (0..s.node.namedChildCount(arguments)) |i| {
        const child = s.node.namedChild(arguments, @intCast(i));
        if (s.node.is(child, "command_argument_sep")) continue;
        if (s.node.is(child, "command_parameter")) {
            if (!std.ascii.eqlIgnoreCase(c.text(child), "-Name")) return c.dynamic(current);
            continue;
        }
        try emit(c, current, c.text(child), .module);
        return;
    }

    try c.dynamic(current);
}

fn manifest(c: *Context, origin: ts.TSNode, current: ts.TSNode, depth: usize) error{OutOfMemory}!void {
    if (depth > 24) return;
    if (s.node.is(current, "string_literal")) return emit(c, origin, c.text(current), .module);
    // Do not inspect executable expressions or script blocks for apparent strings.
    const allowed = [_][]const u8{ "pipeline", "pipeline_chain", "logical_expression", "bitwise_expression", "comparison_expression", "additive_expression", "multiplicative_expression", "format_expression", "range_expression", "array_literal_expression", "unary_expression", "array_expression", "statement_list", "script_block_body", "parenthesized_expression" };
    var valid = false;

    for (allowed) |kind| valid = valid or s.node.is(current, kind);
    if (!valid) return;
    const count = s.node.namedChildCount(current);
    if (count > 1 and !s.node.is(current, "array_literal_expression") and !s.node.is(current, "statement_list")) return c.dynamic(origin);
    for (0..s.node.namedChildCount(current)) |i| try manifest(c, origin, s.node.namedChild(current, @intCast(i)), depth + 1);
}

fn emit(c: *Context, origin: ts.TSNode, text: []const u8, mode: @FieldType(@import("../../analysis/references.zig").ModuleImport, "mode")) !void {
    var raw = std.mem.trim(u8, text, " \t\r\n");
    if (raw.len == 0) return c.dynamic(origin);
    const single = raw[0] == '\'';
    const quoted = single or raw[0] == '"';
    if (quoted) {
        if (raw.len < 2 or raw[raw.len - 1] != raw[0]) return c.dynamic(origin);
        raw = raw[1 .. raw.len - 1];
    }
    if (std.mem.indexOfAny(u8, raw, "`\r\n\x00(){}") != null) return c.dynamic(origin);
    var root_relative = false;
    if (!single and std.ascii.startsWithIgnoreCase(raw, "$PSScriptRoot") and raw.len > 13 and (raw[13] == '/' or raw[13] == '\\')) {
        raw = raw[14..];
        root_relative = true;
    }
    if (!single and std.mem.indexOfScalar(u8, raw, '$') != null) return c.dynamic(origin);
    if (!quoted and std.mem.indexOfAny(u8, raw, " ,;|&") != null) return c.dynamic(origin);
    var path = try std.mem.replaceOwned(u8, c.storage, raw, "\\", "/");
    if (single) path = try std.mem.replaceOwned(u8, c.storage, path, "''", "'");
    if (root_relative) path = try std.fmt.allocPrint(c.storage, "./{s}", .{path});
    try c.emit(.{ .kind = .powershell, .name = path, .span = s.node.span(origin), .mode = mode });
}
