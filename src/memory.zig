//! Wipe owned payloads before release or arena reuse. Borrowed memory is excluded.
const std = @import("std");

pub fn wipe(bytes: []const u8) void {
    std.crypto.secureZero(u8, @constCast(bytes));
}

pub fn free(allocator: std.mem.Allocator, bytes: []const u8) void {
    wipe(bytes);
    if (bytes.len != 0) allocator.rawFree(@constCast(bytes), .of(u8), @returnAddress());
}

/// Requires exclusive access, after all arena workers have joined. Zig 0.17.1
/// exposes its arena lists through State. Keep node headers intact so reset and
/// deinit can still traverse them, and clear the full payload, including slack
/// left behind by individual frees or shrinks.
pub fn wipeArena(arena: *std.heap.ArenaAllocator) void {
    inline for (.{ arena.state.used_list, arena.state.free_list }) |first| {
        var current = first;
        while (current) |node| : (current = node.next) {
            std.debug.assert(!node.size.resizing);
            const size: usize = @bitCast(node.size);
            const header = @sizeOf(@TypeOf(node.*));
            std.debug.assert(size >= header);
            wipe(@as([*]u8, @ptrCast(node))[header..size]);
        }
    }
}

pub fn deinitArena(arena: *std.heap.ArenaAllocator) void {
    wipeArena(arena);
    arena.deinit();
}

pub fn resetArena(arena: *std.heap.ArenaAllocator, mode: std.heap.ArenaAllocator.ResetMode) bool {
    wipeArena(arena);
    return arena.reset(mode);
}

/// Scoped adapter for growable byte buffers. The adapter must outlive allocator
/// calls. Returned buffers may escape, but must later be released with free().
/// Moving remaps and shrinking resizes are rejected so realloc copies into a new
/// allocation and wipes the old one instead of releasing uncleared memory.
pub const WipingAllocator = struct {
    child: std.mem.Allocator,

    pub fn allocator(self: *WipingAllocator) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = release } };
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ra: usize) ?[*]u8 {
        const self: *WipingAllocator = @ptrCast(@alignCast(ctx));
        return self.child.rawAlloc(len, alignment, ra);
    }

    fn resize(ctx: *anyopaque, bytes: []u8, alignment: std.mem.Alignment, len: usize, ra: usize) bool {
        const self: *WipingAllocator = @ptrCast(@alignCast(ctx));
        if (len < bytes.len) return false;
        return self.child.rawResize(bytes, alignment, len, ra);
    }

    fn remap(ctx: *anyopaque, bytes: []u8, alignment: std.mem.Alignment, len: usize, ra: usize) ?[*]u8 {
        return if (resize(ctx, bytes, alignment, len, ra)) bytes.ptr else null;
    }

    fn release(ctx: *anyopaque, bytes: []u8, alignment: std.mem.Alignment, ra: usize) void {
        const self: *WipingAllocator = @ptrCast(@alignCast(ctx));
        wipe(bytes);
        self.child.rawFree(bytes, alignment, ra);
    }
};
