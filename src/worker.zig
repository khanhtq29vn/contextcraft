//! Shared worker sizing and scoped execution. Worker state stays with its caller.

const std = @import("std");
const builtin = @import("builtin");
pub const LockedAllocator = @import("worker/LockedAllocator.zig");

pub const max_count = 8;

/// Zero selects automatic parallelism. Explicit counts bypass size thresholds.
pub fn count(requested: usize, files: usize, bytes: usize) error{InvalidWorkerCount}!usize {
    const workers = try countFiles(requested, files);
    return if (requested == 0 and bytes < 128 * 1024) 1 else workers;
}

/// Source loading selects workers before file sizes are known.
pub fn countFiles(requested: usize, files: usize) error{InvalidWorkerCount}!usize {
    if (requested > max_count) return error.InvalidWorkerCount;
    if (builtin.single_threaded) return 1;
    if (requested == 0 and files < 32) return 1;

    return @min(files, if (requested == 0) @min(max_count, std.Thread.getCpuCount() catch 1) else requested);
}

/// Join every started thread before returning. If spawning fails, the started
/// workers and current thread consume the remaining work through caller state.
pub fn run(items: anytype, comptime execute: anytype) void {
    std.debug.assert(items.len > 0 and items.len <= max_count);
    if (comptime builtin.single_threaded) {
        for (items) |*item| execute(item);
        return;
    }

    var threads: [max_count - 1]std.Thread = undefined;
    var spawned: usize = 0;

    for (items[1..]) |*item| {
        const thread = std.Thread.spawn(.{}, execute, .{item}) catch break;
        threads[spawned] = thread;
        spawned += 1;
    }

    execute(&items[0]);

    for (threads[0..spawned]) |thread| thread.join();
}
