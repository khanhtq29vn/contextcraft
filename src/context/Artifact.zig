const std = @import("std");
const tiers = @import("tiers.zig");

/// Owns serialized output and scores. IDs in selection refer to the input analysis,
/// but no returned data borrows its memory. Treat this value as move-only.
const Artifact = @This();

arena: std.heap.ArenaAllocator,

/// Serialized bytes use the arena's backing allocator. Metadata uses the arena.
content: []const u8,
tokens: usize,
selection: []const tiers.Level,
scores: []const f64,
listing_count: usize,

/// Sorted metadata for detected values and suppressed files. Contains no secrets.
findings: []const @import("../secrets/Finding.zig"),

pub fn deinit(self: *Artifact) void {
    self.arena.child_allocator.free(self.content);
    self.arena.deinit();
    self.* = undefined;
}
