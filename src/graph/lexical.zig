//! Identifier and snake/camel component counts without source-sized token arrays.

const std = @import("std");
const Span = @import("../analysis/Outline.zig").Span;

pub fn count(source: []const u8, query: ?[]const u8) usize {
    if (query) |term| {
        var frequency = [_]usize{0};
        _ = countAll(source, &.{term}, &frequency);
        return frequency[0];
    }

    return countAll(source, &.{}, &.{});
}

/// Fill query frequencies and return the field length. A query counts at most
/// once per identifier, even if several of its components match.
pub fn countAll(source: []const u8, queries: []const []const u8, frequencies: []usize) usize {
    std.debug.assert(queries.len == frequencies.len);
    @memset(frequencies, 0);

    return countInto(source, queries, frequencies);
}

/// Match the same space-separated span text used by ranking without copying it.
/// Overlapping ranges contribute each source byte at most once.
pub fn countSpans(source: []const u8, spans: []const Span, queries: []const []const u8, frequencies: []usize) usize {
    std.debug.assert(queries.len == frequencies.len);
    @memset(frequencies, 0);
    var previous_end: usize = 0;
    var total: usize = 0;

    for (spans) |span| {
        if (!span.valid(source) or span.end <= previous_end) continue;
        total += countInto(source[@max(span.start, previous_end)..span.end], queries, frequencies);
        previous_end = span.end;
    }

    return total;
}

fn countInto(source: []const u8, queries: []const []const u8, frequencies: []usize) usize {
    // Arbitrarily long queries keep the same semantics without an unbounded stack.
    if (queries.len > 64) {
        for (queries, frequencies) |query, *frequency| frequency.* += count(source, query);
        return count(source, null);
    }

    var words: Words = .{ .source = source };
    var total: usize = 0;

    while (words.next()) |word| {
        total += 1;
        var matched: u64 = 0;
        record(word, queries, frequencies, &matched);
        var start: usize = 0;

        for (0..word.len + 1) |i| {
            const boundary = i == word.len or word[i] == '_' or (i > 0 and std.ascii.isUpper(word[i]) and
                (std.ascii.isLower(word[i - 1]) or (i + 1 < word.len and std.ascii.isLower(word[i + 1]))));
            if (!boundary) continue;
            if (i > start and i - start >= 2 and i - start != word.len) {
                total += 1;
                record(word[start..i], queries, frequencies, &matched);
            }

            start = if (i < word.len and word[i] == '_') i + 1 else i;
        }
    }

    return total;
}

fn record(word: []const u8, queries: []const []const u8, frequencies: []usize, matched: *u64) void {
    for (queries, frequencies, 0..) |query, *frequency, i| {
        const bit = @as(u64, 1) << @intCast(i);
        if (matched.* & bit == 0 and std.ascii.eqlIgnoreCase(word, query)) {
            frequency.* += 1;
            matched.* |= bit;
        }
    }
}

const Words = struct {
    source: []const u8,
    offset: usize = 0,

    fn next(self: *Words) ?[]const u8 {
        while (self.offset < self.source.len and delimiter(self.source[self.offset])) self.offset += 1;
        if (self.offset == self.source.len) return null;
        const start = self.offset;
        self.offset += wordLength(self.source[start..]);
        return self.source[start..self.offset];
    }
};

fn delimiter(byte: u8) bool {
    return switch (byte) {
        9, 10, 13, 32...47, 58...64, 91...94, 96, 123...126 => true,
        else => false,
    };
}

fn wordLength(source: []const u8) usize {
    var offset: usize = 0;

    if (std.simd.suggestVectorLength(u8)) |width| {
        const Block = @Vector(width, u8);

        while (source.len - offset >= width) : (offset += width) {
            const bytes: Block = source[offset..][0..width].*;
            const separators = ((bytes >= @as(Block, @splat(9))) & (bytes <= @as(Block, @splat(10)))) |
                (bytes == @as(Block, @splat(13))) |
                ((bytes >= @as(Block, @splat(32))) & (bytes <= @as(Block, @splat(47)))) |
                ((bytes >= @as(Block, @splat(58))) & (bytes <= @as(Block, @splat(64)))) |
                ((bytes >= @as(Block, @splat(91))) & (bytes <= @as(Block, @splat(94)))) |
                (bytes == @as(Block, @splat(96))) |
                ((bytes >= @as(Block, @splat(123))) & (bytes <= @as(Block, @splat(126))));
            if (@reduce(.Or, separators)) return offset + std.simd.firstTrue(separators).?;
        }
    }

    while (offset < source.len and !delimiter(source[offset])) offset += 1;
    return offset;
}
