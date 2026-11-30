//! Independent PageRank arithmetic. Reductions remain scalar to preserve score order.

const std = @import("std");

pub fn initialize(next: []f64, preferences: []const f64, scale: f64) void {
    std.debug.assert(next.len == preferences.len);
    var offset: usize = 0;

    if (std.simd.suggestVectorLength(f64)) |width| {
        const Block = @Vector(width, f64);

        while (next.len - offset >= width) : (offset += width) {
            const values: Block = preferences[offset..][0..width].*;
            next[offset..][0..width].* = @as(Block, @splat(scale)) * values;
        }
    }

    for (next[offset..], preferences[offset..]) |*value, preference| value.* = scale * preference;
}

pub fn divide(values: []f64, sum: f64) void {
    var offset: usize = 0;

    if (std.simd.suggestVectorLength(f64)) |width| {
        const Block = @Vector(width, f64);

        while (values.len - offset >= width) : (offset += width) {
            const block: Block = values[offset..][0..width].*;
            values[offset..][0..width].* = block / @as(Block, @splat(sum));
        }
    }

    for (values[offset..]) |*value| value.* /= sum;
}
