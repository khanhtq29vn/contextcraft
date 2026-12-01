//! Byte classification for source loading. UTF-8 validation remains a separate step.

const std = @import("std");

pub fn hasBinaryControls(bytes: []const u8) bool {
    var offset: usize = 0;

    if (std.simd.suggestVectorLength(u8)) |width| {
        const Block = @Vector(width, u8);

        while (bytes.len - offset >= width) : (offset += width) {
            const block: Block = bytes[offset..][0..width].*;
            // Escape is valid text in files containing ANSI color sequences.
            const invalid = (block <= @as(Block, @splat(8))) |
                (block == @as(Block, @splat(11))) |
                ((block >= @as(Block, @splat(14))) & (block <= @as(Block, @splat(31))) &
                    (block != @as(Block, @splat(27))));
            if (@reduce(.Or, invalid)) return true;
        }
    }

    for (bytes[offset..]) |byte| {
        if (byte <= 8 or byte == 11 or (byte >= 14 and byte <= 31 and byte != 27)) return true;
    }

    return false;
}
