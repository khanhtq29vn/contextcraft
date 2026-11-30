const std = @import("std");
const Scratch = @import("contextcraft").context.Scratch;

test "operation arenas retain bounded capacity and can be reused" {
    var scratch = Scratch.init(std.testing.allocator, 4096);
    defer scratch.deinit();

    for (0..3) |_| {
        const operation = try scratch.operation.allocator().alloc(u8, 128 * 1024);
        @memset(operation, 42);
        _ = try scratch.ranking.allocator().alloc(u64, 8192);
        scratch.reset();
        try std.testing.expect(scratch.operation.queryCapacity() <= scratch.limit);
        try std.testing.expect(scratch.ranking.queryCapacity() <= scratch.limit);
    }
}

test "scratch drops retained memory when shrinking fails" {
    var failing = std.testing.FailingAllocator.init(std.testing.allocator, .{});
    var scratch = Scratch.init(failing.allocator(), 4096);
    defer scratch.deinit();
    _ = try scratch.operation.allocator().alloc(u8, 128 * 1024);
    failing.fail_index = failing.alloc_index;
    failing.resize_fail_index = failing.resize_index;
    scratch.reset();
    try std.testing.expect(scratch.operation.queryCapacity() <= scratch.limit);
}
