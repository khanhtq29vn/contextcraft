//! Bounded source readers preserve input order and own no storage after joining.

const std = @import("std");
const memory = @import("../memory.zig");
const threading = @import("../worker.zig");
const File = @import("File.zig");
const Snapshot = @import("Snapshot.zig");
const Omission = Snapshot.Omission;
const paths = @import("path.zig");
const ReadError = error{ Canceled, OutOfMemory };

pub fn files(backing: std.mem.Allocator, io: std.Io, dir: std.Io.Dir, filenames: []const []const u8, limit: usize, requested: usize) !Snapshot {
    const count = try threading.countFiles(requested, filenames.len);
    var arena = std.heap.ArenaAllocator.init(backing);
    errdefer memory.deinitArena(&arena);
    const storage = arena.allocator();
    const inputs = try storage.alloc(File.Input, filenames.len);

    for (filenames, inputs) |filename, *input| {
        input.* = .{ .path = try paths.normalize(storage, "", filename) orelse return error.InvalidPath };
    }

    // Workers fill distinct source slots. The caller frees every completed read
    // on failure, including reads that finished after another worker failed.
    errdefer for (inputs) |input| if (input.source) |source| memory.free(backing, source);
    const reasons = try backing.alloc(?@FieldType(Omission, "reason"), inputs.len);
    defer backing.free(reasons);
    @memset(reasons, null);

    if (inputs.len > 0) {
        var gate: threading.LockedAllocator = .{ .child = backing };
        var shared: Shared = .{
            .backing = if (count > 1) gate.allocator() else backing,
            .io = io,
            .dir = dir,
            .inputs = inputs,
            .reasons = reasons,
            .limit = limit,
        };
        var workers: [threading.max_count]Worker = undefined;

        for (workers[0..count]) |*worker| worker.* = .{ .shared = &shared };
        threading.run(workers[0..count], Worker.run);
        var failed: ?*const Worker = null;

        for (workers[0..count]) |*worker| {
            if (worker.failure != null and (failed == null or worker.error_file < failed.?.error_file)) failed = worker;
        }

        if (failed) |worker| return worker.failure.?;
    }

    var source_count: usize = 0;
    var omission_count: usize = 0;

    for (inputs, reasons) |input, reason| {
        if (input.source != null) source_count += 1;
        if (reason != null) omission_count += 1;
    }

    const buffers = try storage.alloc([]const u8, source_count);
    const omissions = try storage.alloc(Omission, omission_count);
    source_count = 0;
    omission_count = 0;

    for (inputs, reasons, 0..) |input, reason, id| {
        if (input.source) |source| {
            buffers[source_count] = source;
            source_count += 1;
        }
        if (reason) |value| {
            omissions[omission_count] = .{ .file = id, .reason = value };
            omission_count += 1;
        }
    }

    return .{ .arena = arena, .inputs = inputs, .source_buffers = buffers, .omissions = omissions };
}

const Shared = struct {
    backing: std.mem.Allocator,
    io: std.Io,
    dir: std.Io.Dir,
    inputs: []File.Input,
    reasons: []?@FieldType(Omission, "reason"),
    limit: usize,
    next: std.atomic.Value(usize) = .init(0),
    cancelled: std.atomic.Value(bool) = .init(false),
};

const Worker = struct {
    shared: *Shared,
    failure: ?ReadError = null,
    error_file: usize = 0,

    fn run(self: *Worker) void {
        const shared = self.shared;
        var directory: SourceDirectory = .{ .root = shared.dir, .io = shared.io };
        defer directory.deinit();

        while (!shared.cancelled.load(.acquire)) {
            const id = shared.next.fetchAdd(1, .monotonic);
            if (id >= shared.inputs.len) break;
            const input = &shared.inputs[id];
            const result = readSource(shared.backing, &directory, input.path, shared.limit) catch |err| {
                self.failure = err;
                self.error_file = id;
                shared.cancelled.store(true, .release);
                return;
            };

            switch (result) {
                .source => |bytes| input.source = bytes,
                .omitted => |reason| shared.reasons[id] = reason,
            }
        }
    }
};

const ReadResult = union(enum) {
    source: []u8,
    omitted: @FieldType(Omission, "reason"),
};

/// Each worker retains one parent handle. Prefixes borrow stable input paths,
/// and all handles close before the snapshot leaves the loader.
const SourceDirectory = struct {
    root: std.Io.Dir,
    io: std.Io,
    parent: ?std.Io.Dir = null,
    prefix: []const u8 = "",

    fn deinit(self: *SourceDirectory) void {
        if (self.parent) |parent| parent.close(self.io);
        self.parent = null;
        self.prefix = "";
    }

    fn openParent(self: *SourceDirectory, path: []const u8) !std.Io.Dir {
        const prefix = paths.directory(path);
        if (prefix.len == 0) return self.root;
        if (self.parent != null and std.mem.eql(u8, self.prefix, prefix)) return self.parent.?;

        self.deinit();
        errdefer self.deinit();
        var components = std.mem.splitScalar(u8, prefix, '/');

        // resolve_beneath is ignored on some platforms. Open every component
        // without following symlinks, using the previous handle as its root.
        while (components.next()) |component| {
            const child = try (self.parent orelse self.root).openDir(self.io, component, .{ .follow_symlinks = false });
            if (self.parent) |parent| parent.close(self.io);
            self.parent = child;

            // Windows may open the reparse point itself rather than rejecting it.
            if (@import("builtin").os.tag == .windows) {
                if ((try child.stat(self.io)).kind != .directory) return error.NotDir;
            }
        }

        self.prefix = prefix;
        return self.parent.?;
    }
};

fn readSource(backing: std.mem.Allocator, directory: *SourceDirectory, path: []const u8, limit: usize) ReadError!ReadResult {
    const io = directory.io;
    const parent = directory.openParent(path) catch |err| return unreadable(err);
    const filename = std.fs.path.basenamePosix(path);

    // Check before opening so explicit FIFOs/devices are never read as sources.
    const before = parent.statFile(io, filename, .{ .follow_symlinks = false }) catch |err| return unreadable(err);
    if (before.kind != .file) return .{ .omitted = .not_regular_file };
    if (before.size > limit) return .{ .omitted = .too_large };

    const file = openSource(io, parent, filename) catch |err| return unreadable(err);
    defer file.close(io);

    const opened = file.stat(io) catch |err| return unreadable(err);
    if (opened.kind != .file) return .{ .omitted = .not_regular_file };
    if (opened.size > limit) return .{ .omitted = .too_large };

    var wiping: memory.WipingAllocator = .{ .child = backing };
    const secure = wiping.allocator();
    var reader = file.reader(io, &.{});
    // Match stable files exactly so toOwnedSlice does not copy every source to
    // shrink it. Probe EOF separately, growing only when a file changed size.
    var buffer = try std.ArrayList(u8).initCapacity(secure, @intCast(opened.size));
    defer buffer.deinit(secure);
    const read = reader.interface.readSliceShort(buffer.allocatedSlice()) catch
        return unreadable(reader.err orelse error.ReadFailed);
    buffer.items.len = read;
    if (read > limit) return .{ .omitted = .too_large };

    // Files may grow after stat. Keep reading with the same hard byte limit.
    if (read == buffer.capacity) {
        var probe: [1]u8 = undefined;
        defer memory.wipe(&probe);
        const extra = reader.interface.readSliceShort(&probe) catch
            return unreadable(reader.err orelse error.ReadFailed);
        if (extra != 0) {
            if (read >= limit) return .{ .omitted = .too_large };
            try buffer.append(secure, probe[0]);
            reader.interface.appendRemaining(secure, &buffer, .limited(limit - buffer.items.len + 1)) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                error.StreamTooLong => return .{ .omitted = .too_large },
                error.ReadFailed => return unreadable(reader.err orelse error.ReadFailed),
            };
        }
    }

    const bytes = try buffer.toOwnedSlice(secure);

    errdefer memory.free(backing, bytes);

    // Recheck after reading: a file may grow after either size observation.
    const reason: ?@FieldType(Omission, "reason") = reason: {
        if (bytes.len > limit) break :reason .too_large;

        if (@import("content.zig").hasBinaryControls(bytes)) break :reason .binary;

        if (!std.unicode.utf8ValidateSlice(bytes)) break :reason .invalid_utf8;
        break :reason null;
    };

    if (reason) |omitted| {
        memory.free(backing, bytes);

        return .{ .omitted = omitted };
    }

    return .{ .source = bytes };
}

fn openSource(io: std.Io, parent: std.Io.Dir, filename: []const u8) !std.Io.File {
    const os = @import("builtin").os.tag;

    if (os == .linux or os == .macos) {
        try io.checkCancel();

        // std.Io has no nonblocking-open option. A source replaced with a FIFO
        // after stat must not block before we can validate the opened handle.
        const handle = try std.posix.openat(parent.handle, filename, .{
            .ACCMODE = .RDONLY,
            .NONBLOCK = true,
            .NOFOLLOW = true,
            .CLOEXEC = true,
            .NOCTTY = true,
        }, 0);

        return .{ .handle = handle, .flags = .{ .nonblocking = true } };
    }

    return parent.openFile(io, filename, .{ .follow_symlinks = false, .resolve_beneath = true });
}

fn unreadable(err: anyerror) error{ Canceled, OutOfMemory }!ReadResult {
    if (err == error.Canceled) return error.Canceled;
    if (err == error.OutOfMemory) return error.OutOfMemory;

    return .{ .omitted = .{ .unreadable = err } };
}
