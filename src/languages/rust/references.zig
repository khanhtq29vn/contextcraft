//! Syntax extraction only. No file lookup or project discovery occurs here.

const std = @import("std");
const ts = @import("tree_sitter");
const node = @import("../../syntax/node.zig");
const Reference = @import("../../analysis/references.zig").Reference;

const Context = @import("../../analysis/ReferenceContext.zig");

pub fn collect(c: *Context, current: ts.TSNode) !void {
    if (ts.ts_node_has_error(current)) return;
    if (try extract(c.storage, current, c.source)) |reference| try c.references.append(c.scratch, reference);
}

fn extract(allocator: std.mem.Allocator, current: ts.TSNode, source: []const u8) !?Reference {
    if (node.is(current, "use_declaration")) {
        return .{ .rust_use = .{ .name = node.text(node.field(current, "argument"), source), .span = node.span(current), .context = try rustContext(allocator, current, source), .test_only = rustTest(current, source) } };
    }

    if (node.is(current, "mod_item")) {
        var module: @import("../../analysis/references.zig").RustModule = .{
            .name = node.text(node.field(current, "name"), source),
            .span = node.span(current),
            .context = try rustContext(allocator, current, source),
            .inline_body = !ts.ts_node_is_null(node.field(current, "body")),
            .test_only = rustTest(current, source),
        };

        var sibling = ts.ts_node_prev_named_sibling(current);

        while (node.is(sibling, "attribute_item") or node.is(sibling, "line_comment") or node.is(sibling, "block_comment")) : (sibling = ts.ts_node_prev_named_sibling(sibling)) {
            const raw = node.text(sibling, source);
            const prefix = "#[path";
            if (!std.mem.startsWith(u8, raw, prefix)) {
                if (node.is(sibling, "attribute_item") and std.mem.indexOf(u8, raw, "path") != null) module.unsupported_path = true;
                continue;
            }

            const equals = std.mem.indexOfScalar(u8, raw, '=') orelse continue;
            const value = std.mem.trim(u8, raw[equals + 1 .. raw.len - 1], " \t\r\n");
            if (module.path_override != null) module.unsupported_path = true;
            module.path_override = node.quoted(value);
            if (module.path_override == null) module.unsupported_path = true;
        }

        return .{ .rust_module = module };
    }

    if (!node.is(current, "macro_invocation")) return null;
    const name = node.text(node.field(current, "macro"), source);
    if (!std.mem.eql(u8, name, "include") and !std.mem.eql(u8, name, "include_str") and
        !std.mem.eql(u8, name, "include_bytes")) return null;

    // Only a single literal token is accepted. Token-tree expressions stay unresolved.
    for (0..node.namedChildCount(current)) |i| {
        const child = node.namedChild(current, @intCast(i));
        if (!node.is(child, "token_tree")) continue;
        const raw = node.text(child, source);
        if (raw.len < 2) break;
        const value = std.mem.trim(u8, raw[1 .. raw.len - 1], " \t\r\n");
        const path = node.quoted(value) orelse break;
        // Quoted token sequences are not a single literal.
        if (std.mem.indexOfScalar(u8, path, '"') != null) break;

        return .{ .relative_file = .{ .path = path, .span = node.span(current) } };
    }

    return .{ .dynamic = node.span(current) };
}

fn rustContext(allocator: std.mem.Allocator, current: ts.TSNode, source: []const u8) ![]const []const u8 {
    var context: std.ArrayList([]const u8) = .empty;
    var parent = ts.ts_node_parent(current);

    while (!ts.ts_node_is_null(parent)) : (parent = ts.ts_node_parent(parent)) {
        if (node.is(parent, "mod_item")) try context.append(allocator, node.text(node.field(parent, "name"), source));
    }

    std.mem.reverse([]const u8, context.items);

    return context.toOwnedSlice(allocator);
}

fn rustTest(current: ts.TSNode, source: []const u8) bool {
    var ancestor = current;

    while (!ts.ts_node_is_null(ancestor)) : (ancestor = ts.ts_node_parent(ancestor)) {
        var sibling = ts.ts_node_prev_named_sibling(ancestor);

        while (node.is(sibling, "attribute_item") or node.is(sibling, "line_comment") or node.is(sibling, "block_comment")) : (sibling = ts.ts_node_prev_named_sibling(sibling)) {
            const raw = node.text(sibling, source);
            if (raw.len > 64) continue;
            var buffer: [64]u8 = undefined;
            var count: usize = 0;

            for (raw) |byte| {
                if (!std.ascii.isWhitespace(byte)) {
                    buffer[count] = byte;
                    count += 1;
                }
            }

            if (std.mem.eql(u8, buffer[0..count], "#[cfg(test)]")) return true;
        }
    }

    return false;
}
