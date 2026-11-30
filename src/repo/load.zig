//! Bounded source readers preserve input order and own no storage after joining.

const std = @import("std");
const threading = @import("../worker.zig");
const File = @import("File.zig");
const Snapshot = @import("Snapshot.zig");
const Omission = Snapshot.Omission;
const paths = @import("path.zig");
const ReadError = error{ Canceled, OutOfMemory };

pub fn files(backing: std.mem.Allocator, io: std.Io, dir: std.Io.Dir, filenames: []const []const u8, limit: usize, requested: usize) !Snapshot {
    const count = try threading.countFiles(requested, filenames.len);
    var arena = std.heap.ArenaAllocator.init(backing);
    errdefer arena.deinit();
    const storage = arena.allocator();
    const inputs = try storage.alloc(File.Input, filenames.len);

    for (filenames, inputs) |filename, *input| {
        input.* = .{ .path = try paths.normalize(storage, "", filename) orelse return error.InvalidPath };
    }

    // Workers fill distinct source slots. The caller frees every completed read
    // on failure, including reads that finished after another worker failed.
    errdefer for (inputs) |input| if (input.source) |source| backing.free(source);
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

        while (!shared.cancelled.load(.acquire)) {
            const id = shared.next.fetchAdd(1, .monotonic);
            if (id >= shared.inputs.len) break;
            const input = &shared.inputs[id];
            const result = readSource(shared.backing, shared.io, shared.dir, input.path, shared.limit) catch |err| {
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

fn readSource(backing: std.mem.Allocator, io: std.Io, dir: std.Io.Dir, path: []const u8, limit: usize) ReadError!ReadResult {
    // Check before opening so explicit FIFOs/devices are never read as sources.
    const before = dir.statFile(io, path, .{ .follow_symlinks = false }) catch |err| return unreadable(err);
    if (before.kind != .file) return .{ .omitted = .not_regular_file };
    if (before.size > limit) return .{ .omitted = .too_large };

    const file = dir.openFile(io, path, .{
        .follow_symlinks = false,
        .resolve_beneath = true,
    }) catch |err| return unreadable(err);
    defer file.close(io);

    const opened = file.stat(io) catch |err| return unreadable(err);
    if (opened.kind != .file) return .{ .omitted = .not_regular_file };
    if (opened.size > limit) return .{ .omitted = .too_large };

    var reader = file.reader(io, &.{});
    // Allocate from the observed size, leaving one byte for an EOF probe. A
    // growing reader buffer can otherwise retain excess capacity for every file.
    var buffer = try std.ArrayList(u8).initCapacity(backing, @intCast(opened.size + 1));
    defer buffer.deinit(backing);
    const read = reader.interface.readSliceShort(buffer.allocatedSlice()) catch
        return unreadable(reader.err orelse error.ReadFailed);
    buffer.items.len = read;
    if (read > limit) return .{ .omitted = .too_large };

    // Files may grow after stat. Keep reading with the same hard byte limit.
    if (read == buffer.capacity) {
        reader.interface.appendRemaining(backing, &buffer, .limited(limit - read + 1)) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.StreamTooLong => return .{ .omitted = .too_large },
            error.ReadFailed => return unreadable(reader.err orelse error.ReadFailed),
        };
    }

    const bytes = try buffer.toOwnedSlice(backing);

    errdefer backing.free(bytes);

    // Recheck after reading: a file may grow after either size observation.
    const reason: ?@FieldType(Omission, "reason") = reason: {
        if (bytes.len > limit) break :reason .too_large;

        if (@import("content.zig").hasBinaryControls(bytes)) break :reason .binary;

        if (!std.unicode.utf8ValidateSlice(bytes)) break :reason .invalid_utf8;
        break :reason null;
    };

    if (reason) |omitted| {
        backing.free(bytes);

        return .{ .omitted = omitted };
    }

    return .{ .source = bytes };
}

fn unreadable(err: anyerror) error{ Canceled, OutOfMemory }!ReadResult {
    if (err == error.Canceled) return error.Canceled;
    if (err == error.OutOfMemory) return error.OutOfMemory;

    return .{ .omitted = .{ .unreadable = err } };
}
