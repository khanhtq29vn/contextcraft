//! CSS escapes decode literal paths without evaluating Sass expressions.

const std = @import("std");
const Context = @import("../../analysis/ReferenceContext.zig");

pub fn decode(c: *Context, raw: []const u8) !?[]const u8 {
    var value = std.mem.trim(u8, raw, " \t\r\n");
    if (value.len == 0) return null;
    const quoted = value[0] == '\'' or value[0] == '"';
    if (quoted) {
        if (value.len < 2 or value[value.len - 1] != value[0]) return null;
        value = value[1 .. value.len - 1];
    }
    if (std.mem.indexOf(u8, value, "#{") != null or std.mem.indexOf(u8, value, "${") != null or std.mem.indexOfScalar(u8, value, 0) != null) return null;
    if (std.mem.indexOfScalar(u8, value, '\\') == null) {
        if (!quoted and std.mem.indexOfAny(u8, value, " \t\r\n\x0c") != null) return null;
        return value;
    }
    var output: std.ArrayList(u8) = .empty;
    var i: usize = 0;

    while (i < value.len) {
        const byte = value[i];
        i += 1;
        if (byte != '\\') {
            if (!quoted and std.ascii.isWhitespace(byte)) return null;
            try output.append(c.scratch, byte);
            continue;
        }
        if (i == value.len) return null;
        if (value[i] == '\n' or value[i] == '\r' or value[i] == '\x0c') {
            if (value[i] == '\r' and i + 1 < value.len and value[i + 1] == '\n') i += 1;
            i += 1;
            continue;
        }
        if (!std.ascii.isHex(value[i])) {
            try output.append(c.scratch, value[i]);
            i += 1;
            continue;
        }

        var point: u32 = 0;
        var digits: usize = 0;
        while (i < value.len and digits < 6 and std.ascii.isHex(value[i])) : (digits += 1) {
            point = point * 16 + (std.fmt.charToDigit(value[i], 16) catch unreachable);
            i += 1;
        }
        if (i < value.len and std.ascii.isWhitespace(value[i])) {
            if (value[i] == '\r' and i + 1 < value.len and value[i + 1] == '\n') i += 1;
            i += 1;
        }
        if (point == 0 or point > 0x10ffff or (point >= 0xd800 and point <= 0xdfff)) point = 0xfffd;
        var bytes: [4]u8 = undefined;
        const len = std.unicode.utf8Encode(@intCast(point), &bytes) catch unreachable;
        try output.appendSlice(c.scratch, bytes[0..len]);
    }

    return try c.storage.dupe(u8, output.items);
}
