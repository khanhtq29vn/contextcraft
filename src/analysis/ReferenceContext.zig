//! File-local extraction state. Native nodes are used only during the tree walk.

const std = @import("std");
const ts = @import("tree_sitter");
const syntax = @import("../syntax/literals.zig");
const refs = @import("references.zig");
const Definition = @import("Definition.zig");

const Context = @This();
storage: std.mem.Allocator,
scratch: std.mem.Allocator,
language: @import("../languages/registry.zig").Id,
source: []const u8,
root: ts.TSNode,

/// Cached file-wide namespace text borrows source. Lexical scopes are not cached here.
file_namespace: ?[]const u8 = null,
references: std.ArrayList(refs.Reference) = .empty,
definitions: std.ArrayList(Definition) = .empty,

pub fn emit(self: *Context, value: refs.ModuleImport) !void {
    if (value.name.len == 0) return;
    try self.references.append(self.scratch, .{ .module = value });
}

pub fn dynamic(self: *Context, current: ts.TSNode) !void {
    try self.references.append(self.scratch, .{ .dynamic = syntax.node.span(current) });
}

pub fn define(self: *Context, current: ts.TSNode, kind: Definition.Kind, name: []const u8) !void {
    if (name.len == 0) return;
    try self.definitions.append(self.scratch, .{ .kind = kind, .name = name, .span = syntax.node.span(current) });
}

pub fn text(self: *const Context, current: ts.TSNode) []const u8 {
    return syntax.node.text(current, self.source);
}

/// Restricted quoted paths, including JSON-compatible double-quoted escapes.
/// Language-specific raw strings and escape rules require dedicated decoders.
pub fn literal(self: *Context, current: ts.TSNode) !?[]const u8 {
    return syntax.decodeQuoted(self.storage, self.scratch, self.text(current));
}

pub fn file(self: *Context, current: ts.TSNode, kind: refs.ImportKind, value: ts.TSNode) !void {
    const path = try self.literal(value) orelse return self.dynamic(current);
    try self.emit(.{ .kind = kind, .name = path, .span = syntax.node.span(current), .mode = .file });
}
