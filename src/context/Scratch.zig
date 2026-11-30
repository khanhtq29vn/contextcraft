//! Operation data never escapes into Artifact. Ranking work is released before
//! rendering starts, and retained capacity is bounded for long-lived engines.

const std = @import("std");
const Scratch = @This();

pub const retained_limit = 4 * 1024 * 1024;

operation: std.heap.ArenaAllocator,
ranking: std.heap.ArenaAllocator,
limit: usize,

pub fn init(backing: std.mem.Allocator, limit: usize) Scratch {
    return .{
        .operation = .init(backing),
        .ranking = .init(backing),
        .limit = limit,
    };
}

pub fn deinit(self: *Scratch) void {
    self.ranking.deinit();
    self.operation.deinit();
    self.* = undefined;
}

pub fn resetRanking(self: *Scratch) void {
    resetArena(&self.ranking, self.limit);
}

pub fn reset(self: *Scratch) void {
    self.resetRanking();
    resetArena(&self.operation, self.limit);
}

fn resetArena(arena: *std.heap.ArenaAllocator, limit: usize) void {
    // A failed shrink can leave the old chunk in Zig 0.17.1. Enforce the cap
    // even when the backing allocator cannot resize or allocate a replacement.
    if (!arena.reset(.{ .retain_with_limit = limit })) _ = arena.reset(.free_all);
}
