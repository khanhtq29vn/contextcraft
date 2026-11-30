//! Byte classification for source loading. UTF-8 validation remains a separate step.

const std = @import("std");

pub fn hasBinaryControls(bytes: []const u8) bool {
    var offset: usize = 0;

    if (std.simd.suggestVectorLength(u8)) |width| {
        const Block = @Vector(width, u8);

        while (bytes.len - offset >= width) : (offset += width) {
            const block: Block = bytes[offset..][0..width].*;
            const invalid = (block <= @as(Block, @splat(8))) |
                (block == @as(Block, @splat(11))) |
                ((block >= @as(Block, @splat(14))) & (block <= @as(Block, @splat(31))));
            if (@reduce(.Or, invalid)) return true;
        }
    }

    for (bytes[offset..]) |byte| {
        if (byte <= 8 or byte == 11 or (byte >= 14 and byte <= 31)) return true;
    }

    return false;
}
