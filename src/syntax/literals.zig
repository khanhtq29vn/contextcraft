//! Conservative syntax utilities. Decoded strings use retained storage or borrow source.

const std = @import("std");
const ts = @import("tree_sitter");
pub const node = @import("node.zig");

pub fn child(current: ts.TSNode, name: []const u8) ?ts.TSNode {
    for (0..node.namedChildCount(current)) |i| {
        const value = node.namedChild(current, @intCast(i));
        if (node.is(value, name)) return value;
    }

    return null;
}

/// Conservative quoted text only. No escapes, line breaks, or common interpolation
/// markers are accepted. This is a restricted fallback, not a language decoder.
pub fn literalText(text: []const u8) ?[]const u8 {
    const value = std.mem.trim(u8, text, " \t\r\n");
    if (value.len < 2) return null;
    const quote = value[0];
    if ((quote != '"' and quote != '\'' and quote != '`') or value[value.len - 1] != quote) return null;
    const inside = value[1 .. value.len - 1];
    if (std.mem.indexOfAny(u8, inside, "\\\x00\r\n") != null or std.mem.indexOf(u8, inside, "${") != null or std.mem.indexOf(u8, inside, "#{") != null) return null;

    return inside;
}

/// Accept plain quotes or JSON-compatible double-quoted escapes only.
/// Other language literal forms require a dedicated decoder.
pub fn decodeQuoted(storage: std.mem.Allocator, scratch: std.mem.Allocator, text: []const u8) !?[]const u8 {
    const raw = std.mem.trim(u8, text, " \t\r\n");
    if (literalText(raw)) |value| return value;
    if (raw.len < 2 or raw[0] != '"' or raw[raw.len - 1] != '"' or std.mem.indexOf(u8, raw, "${") != null or std.mem.indexOf(u8, raw, "#{") != null) return null;
    const parsed = std.json.parseFromSlice([]const u8, scratch, raw, .{ .allocate = .alloc_always }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return null,
    };

    defer parsed.deinit();

    return try storage.dupe(u8, parsed.value);
}

pub fn compact(storage: std.mem.Allocator, text: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;

    for (text) |byte| if (!std.ascii.isWhitespace(byte)) {
        try out.append(storage, byte);
    };

    return out.toOwnedSlice(storage);
}
