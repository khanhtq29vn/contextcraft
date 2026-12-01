//! XML escaping copies ordinary text in spans and validates non-ASCII codepoints.

const std = @import("std");

pub fn escape(writer: *std.Io.Writer, value: []const u8) !void {
    var offset: usize = 0;
    var start: usize = 0;

    while (offset < value.len) {
        offset += plainAsciiLength(value[offset..]);
        if (offset == value.len) break;
        const byte = value[offset];

        if (byte >= 0x80) {
            const length = std.unicode.utf8ByteSequenceLength(byte) catch return error.InvalidUtf8;
            if (length > value.len - offset) return error.InvalidUtf8;
            const codepoint = std.unicode.utf8Decode(value[offset..][0..length]) catch return error.InvalidUtf8;
            if (codepoint == 0xfffe or codepoint == 0xffff) return error.InvalidXmlCharacter;
            offset += length;
            continue;
        }

        const replacement: []const u8 = switch (byte) {
            '&' => "&amp;",
            '<' => "&lt;",
            '>' => "&gt;",
            '"' => "&quot;",
            '\'' => "&apos;",
            '\n' => "&#10;",
            '\r' => "&#13;",
            '\t' => "&#9;",
            else => return error.InvalidXmlCharacter,
        };

        try writer.writeAll(value[start..offset]);
        try writer.writeAll(replacement);
        offset += 1;
        start = offset;
    }

    try writer.writeAll(value[start..]);
}

fn plainAsciiLength(value: []const u8) usize {
    var offset: usize = 0;

    if (std.simd.suggestVectorLength(u8)) |width| {
        const Block = @Vector(width, u8);

        while (value.len - offset >= width) : (offset += width) {
            const block: Block = value[offset..][0..width].*;
            const special = (block < @as(Block, @splat(32))) |
                (block >= @as(Block, @splat(0x80))) |
                (block == @as(Block, @splat('&'))) |
                (block == @as(Block, @splat('<'))) |
                (block == @as(Block, @splat('>'))) |
                (block == @as(Block, @splat('"'))) |
                (block == @as(Block, @splat('\'')));
            if (@reduce(.Or, special)) return offset + std.simd.firstTrue(special).?;
        }
    }

    while (offset < value.len) : (offset += 1) {
        const byte = value[offset];
        if (byte < 32 or byte >= 0x80 or byte == '&' or byte == '<' or byte == '>' or byte == '"' or byte == '\'') break;
    }

    return offset;
}
