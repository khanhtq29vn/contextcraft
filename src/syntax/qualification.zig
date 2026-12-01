//! Name assembly mechanics. The caller supplies all grammar-specific recognition.

const std = @import("std");
const ts = @import("tree_sitter");

pub const Options = struct {
    storage: std.mem.Allocator,
    scratch: std.mem.Allocator,
    source: []const u8,
    prefix: []const u8 = "",
    separator: []const u8 = ".",
};

/// Ancestor text borrows source only during assembly. The returned name owns storage.
pub fn qualified(current: ts.TSNode, local: []const u8, options: Options, comptime enclosingName: fn (ts.TSNode, []const u8) []const u8) ![]const u8 {
    var parts: std.ArrayList([]const u8) = .empty;
    if (local.len != 0) try parts.append(options.scratch, local);
    var parent = ts.ts_node_parent(current);

    while (!ts.ts_node_is_null(parent)) : (parent = ts.ts_node_parent(parent)) {
        const name = enclosingName(parent, options.source);
        if (name.len != 0) try parts.append(options.scratch, name);
    }

    if (options.prefix.len != 0) try parts.append(options.scratch, options.prefix);
    std.mem.reverse([]const u8, parts.items);

    return std.mem.join(options.storage, options.separator, parts.items);
}
