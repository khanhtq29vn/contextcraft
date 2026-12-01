const std = @import("std");
const scan = @import("contextcraft").repo.scan;

extern "c" fn mkfifoat(c_int, [*:0]const u8, std.posix.mode_t) c_int;

test "a source replaced by a FIFO opens without blocking and is rejected" {
    const os = @import("builtin").os.tag;
    if (os != .linux and os != .macos) return error.SkipZigTest;

    const io = std.testing.io;
    var temporary = std.testing.tmpDir(.{});
    defer temporary.cleanup();
    const root = try temporary.dir.realPathFileAlloc(io, ".", std.testing.allocator);
    defer std.testing.allocator.free(root);
    try temporary.dir.writeFile(io, .{ .sub_path = "regular", .data = "source" });
    try std.testing.expectEqual(@as(c_int, 0), mkfifoat(temporary.dir.handle, "source", 0o600));

    // Keep a writer present so a regression fails an assertion instead of
    // hanging the test process. The mocked stat models a successful precheck
    // immediately before another process replaces the regular file with a FIFO.
    const anchor: std.Io.File = .{
        .handle = try std.posix.openat(temporary.dir.handle, "source", .{ .ACCMODE = .RDWR, .NONBLOCK = true, .CLOEXEC = true }, 0),
        .flags = .{ .nonblocking = true },
    };
    defer anchor.close(io);

    const Race = struct {
        fn before(userdata: ?*anyopaque, dir: std.Io.Dir, _: []const u8, options: std.Io.Dir.StatFileOptions) std.Io.Dir.StatFileError!std.Io.File.Stat {
            return std.testing.io.vtable.dirStatFile(userdata, dir, "regular", options);
        }

        fn opened(userdata: ?*anyopaque, file: std.Io.File) std.Io.File.StatError!std.Io.File.Stat {
            const raw_flags = std.c.fcntl(file.handle, std.c.F.GETFL);
            if (raw_flags < 0) return error.Unexpected;
            const flags: std.posix.O = @bitCast(@as(u32, @intCast(raw_flags)));
            if (!flags.NONBLOCK or !file.flags.nonblocking) return error.AccessDenied;
            return std.testing.io.vtable.fileStat(userdata, file);
        }
    };
    var vtable = io.vtable.*;
    vtable.dirStatFile = Race.before;
    vtable.fileStat = Race.opened;
    var raced_io = io;
    raced_io.vtable = &vtable;

    var snapshot = try scan.readFiles(std.testing.allocator, raced_io, root, &.{"source"}, .{ .max_file_size_bytes = 1024, .workers = 1 });
    defer snapshot.deinit();
    try std.testing.expectEqual(@as(usize, 1), snapshot.omissions.len);
    try std.testing.expect(snapshot.omissions[0].reason == .not_regular_file);
    try std.testing.expectEqual(null, snapshot.inputs[0].source);
}
