const std = @import("std");
const memory = @import("../memory.zig");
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
    memory.free(self.arena.child_allocator, self.content);
    memory.deinitArena(&self.arena);
    self.* = undefined;
}
