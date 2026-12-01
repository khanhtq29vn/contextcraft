//! Short-lived gate around caller allocators that may not support concurrent use.
//! Every worker is joined before this wrapper leaves scope.

const std = @import("std");

const LockedAllocator = @This();

child: std.mem.Allocator,
mutex: std.atomic.Mutex = .unlocked,

pub fn allocator(self: *LockedAllocator) std.mem.Allocator {
    return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
}

fn lock(self: *LockedAllocator) void {
    while (!self.mutex.tryLock()) std.atomic.spinLoopHint();
}

fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ra: usize) ?[*]u8 {
    const self: *LockedAllocator = @ptrCast(@alignCast(ctx));
    self.lock();
    defer self.mutex.unlock();

    return self.child.rawAlloc(len, alignment, ra);
}

fn resize(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, len: usize, ra: usize) bool {
    const self: *LockedAllocator = @ptrCast(@alignCast(ctx));
    self.lock();
    defer self.mutex.unlock();

    return self.child.rawResize(memory, alignment, len, ra);
}

fn remap(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, len: usize, ra: usize) ?[*]u8 {
    const self: *LockedAllocator = @ptrCast(@alignCast(ctx));
    self.lock();
    defer self.mutex.unlock();

    return self.child.rawRemap(memory, alignment, len, ra);
}

fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ra: usize) void {
    const self: *LockedAllocator = @ptrCast(@alignCast(ctx));
    self.lock();
    defer self.mutex.unlock();
    self.child.rawFree(memory, alignment, ra);
}
