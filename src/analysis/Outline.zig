//! All offsets refer to the exact UTF-8 source supplied to the analyzer.

const std = @import("std");

pub const Span = struct {
    start: usize,
    end: usize,

    pub fn lessThan(_: void, a: Span, b: Span) bool {
        return a.start < b.start or (a.start == b.start and a.end < b.end);
    }

    pub fn valid(self: Span, source: []const u8) bool {
        return self.start < self.end and self.end <= source.len and
            boundary(source, self.start) and boundary(source, self.end);
    }

    fn boundary(source: []const u8, offset: usize) bool {
        return offset == source.len or source[offset] & 0xc0 != 0x80;
    }
};

const Outline = @This();

imports: []const Span = &.{},
signatures: []const Span = &.{},
documentation: []const Span = &.{},
extras: []const Span = &.{},
has_syntax_errors: bool = false,

/// Temporary growable buffers. `freeze` copies only retained ranges to result storage.
pub const Builder = struct {
    imports: std.ArrayList(Span) = .empty,
    signatures: std.ArrayList(Span) = .empty,
    documentation: std.ArrayList(Span) = .empty,
    extras: std.ArrayList(Span) = .empty,

    pub fn freeze(self: *Builder, allocator: std.mem.Allocator, has_errors: bool) !Outline {
        return .{
            .imports = try freezeSpans(allocator, self.imports.items),
            .signatures = try freezeSpans(allocator, self.signatures.items),
            .documentation = try freezeSpans(allocator, self.documentation.items),
            .extras = try freezeSpans(allocator, self.extras.items),
            .has_syntax_errors = has_errors,
        };
    }

    fn freezeSpans(allocator: std.mem.Allocator, spans: []Span) ![]const Span {
        std.mem.sort(Span, spans, {}, Span.lessThan);
        var count: usize = 0;

        for (spans) |span| {
            if (count > 0 and std.meta.eql(spans[count - 1], span)) continue;
            spans[count] = span;
            count += 1;
        }

        return allocator.dupe(Span, spans[0..count]);
    }
};

pub const Tier = enum { signatures, skeleton };

const SpanMerge = struct {
    groups: []const []const Span,
    positions: [4]usize = @splat(0),

    fn next(self: *SpanMerge) ?Span {
        if (self.groups.len == 1) {
            const position = self.positions[0];
            if (position == self.groups[0].len) return null;
            self.positions[0] += 1;

            return self.groups[0][position];
        }

        var selected: ?usize = null;

        for (self.groups, 0..) |group, id| {
            const position = self.positions[id];
            if (position == group.len) continue;
            if (selected) |current| {
                const first = self.groups[current][self.positions[current]];
                if (group[position].start >= first.start) continue;
            }

            selected = id;
        }

        const id = selected orelse return null;
        const span = self.groups[id][self.positions[id]];
        self.positions[id] += 1;

        return span;
    }
};

/// Caller owns the returned bytes and frees them with `allocator`.
/// Invalid ranges are rejected before any source slicing takes place.
pub fn render(allocator: std.mem.Allocator, source: []const u8, outline: Outline, tier: Tier) ![]u8 {
    var output: std.ArrayList(u8) = .empty;
    errdefer output.deinit(allocator);
    try renderInto(allocator, &output, source, outline, tier);
    return output.toOwnedSlice(allocator);
}

/// Replace output while retaining its capacity. Its bytes remain valid until the
/// next mutation or deinit. Source must not alias the reusable output buffer.
pub fn renderInto(allocator: std.mem.Allocator, output: *std.ArrayList(u8), source: []const u8, outline: Outline, tier: Tier) !void {
    output.clearRetainingCapacity();
    var groups = [_][]const Span{ outline.imports, outline.signatures, outline.documentation, outline.extras };
    const group_count: usize = if (tier == .skeleton) 4 else 2;
    const selected = groups[0..group_count];
    var ordered = true;

    for (selected) |group| {
        for (group, 0..) |span, id| {
            if (!span.valid(source)) return error.InvalidSpan;
            if (id > 0 and span.start < group[id - 1].start) ordered = false;
        }
    }

    // Parser results and redacted views preserve start order. Keep support for
    // caller-built outlines whose groups are not ordered.
    var fallback: std.ArrayList(Span) = .empty;
    defer fallback.deinit(allocator);

    if (!ordered) {
        for (selected) |group| try fallback.appendSlice(allocator, group);
        std.mem.sort(Span, fallback.items, {}, Span.lessThan);
        selected[0] = fallback.items;

        for (selected[1..]) |*group| group.* = &.{};
    }

    var active: usize = 0;

    for (selected) |group| {
        if (group.len == 0) continue;
        groups[active] = group;
        active += 1;
    }

    var spans: SpanMerge = .{ .groups = groups[0..active] };
    var previous_end: usize = 0;
    var next = spans.next();

    while (next) |first| {
        var span = first;
        next = spans.next();

        while (next) |candidate| {
            if (candidate.start > span.end) break;
            span.end = @max(span.end, candidate.end);
            next = spans.next();
        }

        const text = std.mem.trimEnd(u8, source[span.start..span.end], " \t\r\n");
        if (text.len == 0) continue;
        if (output.items.len != 0) {
            const gap = source[previous_end..span.start];
            if (std.mem.trim(u8, gap, " \t\r\n,").len == 0) {
                try output.appendSlice(allocator, gap);
                try output.appendSlice(allocator, text);
                previous_end = span.start + text.len;
                continue;
            }

            try output.append(allocator, '\n');
        }

        const line_start = if (std.mem.lastIndexOfScalar(u8, source[0..span.start], '\n')) |newline| newline + 1 else 0;
        const prefix = source[line_start..span.start];
        if (std.mem.trim(u8, prefix, " \t").len == 0) try output.appendSlice(allocator, prefix);
        try output.appendSlice(allocator, text);
        previous_end = span.start + text.len;
    }
}
