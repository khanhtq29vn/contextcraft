//! Fidelity content is independent of ranking and serialization.

const std = @import("std");
const memory = @import("../memory.zig");
const File = @import("../repo/File.zig");
const renderInto = @import("../analysis/Outline.zig").renderInto;

pub const Level = enum(u2) {
    tree,
    sigs,
    skel,
    full,

    pub fn utility(self: Level) f64 {
        return switch (self) {
            .tree => 0,
            .sigs => 0.45,
            .skel => 0.82,
            .full => 1,
        };
    }

    pub fn label(self: Level) []const u8 {
        return switch (self) {
            .tree => "TREE",
            .sigs => "SIGS",
            .skel => "SKEL",
            .full => "FULL",
        };
    }
};

pub const FileTiers = struct { content: [4]?[]const u8 = .{ "", null, null, null } };

/// Storage is an arena. FULL borrows the analysis source until serialization.
/// Only tiers at or below maximum are rendered.
pub fn build(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, maximum: Level) ![]FileTiers {
    const result = try storage.alloc(FileTiers, sources.len);
    var wiping: memory.WipingAllocator = .{ .child = scratch };
    const secure = wiping.allocator();
    var rendered: std.ArrayList(u8) = .empty;
    defer rendered.deinit(secure);

    for (sources, result) |file, *tiers| {
        tiers.* = .{};
        const source = file.source orelse continue;
        if (maximum == .full) tiers.content[3] = source;
        if (file.language == null) continue;

        for ([_]@import("../analysis/Outline.zig").Tier{ .signatures, .skeleton }, 1..) |tier, i| {
            if (i > @backingInt(maximum)) break;
            try renderInto(secure, &rendered, source, file.outline, tier);
            if (rendered.items.len > 0) tiers.content[i] = try storage.dupe(u8, rendered.items);
        }
    }

    return result;
}
