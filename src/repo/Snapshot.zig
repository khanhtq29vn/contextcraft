const std = @import("std");
const memory = @import("../memory.zig");
const File = @import("File.zig");

pub const Omission = struct {
    /// Index into Snapshot.inputs, also the file ID after Analysis.init.
    file: File.Id,
    reason: union(enum) {
        binary,
        invalid_utf8,
        too_large,
        not_regular_file,
        unreadable: anyerror,
    },
};

/// Owns every input path, source buffer, and omission. Treat as move-only.
/// Backing allocator must remain valid until deinit. All slices expire then.
const Snapshot = @This();

arena: std.heap.ArenaAllocator,

/// Source allocations use the arena's backing allocator and transfer to Analysis.
source_buffers: []const []const u8 = &.{},

inputs: []const File.Input,
omissions: []const Omission,

pub fn deinit(self: *Snapshot) void {
    for (self.source_buffers) |buffer| memory.free(self.arena.child_allocator, buffer);
    memory.deinitArena(&self.arena);
    self.* = undefined;
}
