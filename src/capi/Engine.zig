//! Foreign callers own this stable address and serialize all engine operations.

const std = @import("std");
const cc = @import("contextcraft");

const Engine = @This();

value: cc.Engine,
io_backend: std.Io.Threaded,

pub fn create() !*Engine {
    const allocator = std.heap.c_allocator;
    const self = try allocator.create(Engine);
    errdefer allocator.destroy(self);

    self.* = .{
        .value = try cc.Engine.init(allocator),
        .io_backend = .init(allocator, .{}),
    };

    return self;
}

pub fn destroy(self: *Engine) void {
    self.value.deinit();
    self.io_backend.deinit();
    std.heap.c_allocator.destroy(self);
}
