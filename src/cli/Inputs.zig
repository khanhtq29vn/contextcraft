//! Validate CLI targets before discovery. Strings use the caller's operation arena.

const std = @import("std");
const builtin = @import("builtin");
const cc = @import("contextcraft");
const Diagnostic = @import("Diagnostic.zig");
const Inputs = @This();

root: []const u8,
directory: bool,
files: []const []const u8,
excluded_output: ?[]const u8 = null,

/// Allocator must be an arena. It owns returned paths, arrays, and lookup storage.
pub fn init(allocator: std.mem.Allocator, io: std.Io, targets: []const []const u8, output: ?[]const u8, diagnostic: *Diagnostic) !Inputs {
    if (targets.len == 0) {
        diagnostic.* = .{ .kind = .empty_path };
        return error.InvalidArguments;
    }
    const first = try statInput(io, targets[0], diagnostic);
    const directory = targets.len == 1 and first.kind == .directory;
    const root = try canonicalInput(allocator, io, if (directory) targets[0] else ".", diagnostic);
    const files = try allocator.alloc([]const u8, if (directory) 0 else targets.len);
    var seen: std.StringHashMapUnmanaged(void) = .empty;

    if (!directory) {
        const count = std.math.cast(u32, targets.len) orelse return error.OutOfMemory;
        try seen.ensureTotalCapacity(allocator, count);

        for (targets, 0..) |target, id| {
            const stat = if (id == 0) first else try statInput(io, target, diagnostic);
            if (stat.kind == .directory) {
                diagnostic.* = .{ .kind = .mixed_inputs, .option = target };
                return error.InvalidArguments;
            }
            if (stat.kind != .file) {
                diagnostic.* = .{ .kind = .invalid_input, .option = target, .expected = "expected a regular file. Symlinks and special files cannot be inputs" };
                return error.InvalidArguments;
            }
            const normalized = try cc.repo.path.normalize(allocator, "", target) orelse {
                diagnostic.* = .{ .kind = .invalid_input, .option = target, .expected = "file paths must be relative to the current directory and stay inside it" };
                return error.InvalidArguments;
            };
            const entry = seen.getOrPutAssumeCapacity(normalized);
            if (entry.found_existing) {
                diagnostic.* = .{ .kind = .invalid_input, .option = target, .expected = "the same file was supplied more than once" };
                return error.InvalidArguments;
            }
            files[id] = normalized;
        }
    }

    var result: Inputs = .{ .root = root, .directory = directory, .files = files };
    const destination = try outputPath(allocator, io, output, diagnostic) orelse return result;

    if (directory) {
        const relative = try std.fs.path.relativeAlloc(allocator, root, null, root, destination);
        if (builtin.os.tag == .windows) std.mem.replaceScalar(u8, relative, '\\', '/');
        if (relative.len > 0 and !std.fs.path.isAbsolute(relative) and
            !std.mem.eql(u8, relative, "..") and !std.mem.startsWith(u8, relative, "../"))
        {
            result.excluded_output = relative;
        }
    } else {
        for (result.files) |filename| {
            const source = try canonicalInput(allocator, io, filename, diagnostic);
            if (std.mem.eql(u8, source, destination)) {
                diagnostic.* = .{ .kind = .output_is_input, .option = output.? };
                return error.InvalidArguments;
            }
        }
    }

    return result;
}

fn statInput(io: std.Io, path: []const u8, diagnostic: *Diagnostic) !std.Io.File.Stat {
    return std.Io.Dir.cwd().statFile(io, path, .{ .follow_symlinks = false }) catch |err| {
        if (err == error.OutOfMemory or err == error.Canceled) return err;
        diagnostic.* = .{ .kind = .input_failure, .option = path, .expected = Diagnostic.describe(err) };
        return error.InputFailure;
    };
}

fn canonicalInput(allocator: std.mem.Allocator, io: std.Io, path: []const u8, diagnostic: *Diagnostic) ![]const u8 {
    return std.Io.Dir.cwd().realPathFileAlloc(io, path, allocator) catch |err| {
        if (err == error.OutOfMemory or err == error.Canceled) return err;
        diagnostic.* = .{ .kind = .input_failure, .option = path, .expected = Diagnostic.describe(err) };
        return error.InputFailure;
    };
}

fn outputPath(allocator: std.mem.Allocator, io: std.Io, output: ?[]const u8, diagnostic: *Diagnostic) !?[]const u8 {
    const path = output orelse return null;
    if (std.mem.eql(u8, path, "-")) return null;
    return canonicalOutput(allocator, io, path) catch |err| {
        if (err == error.OutOfMemory or err == error.Canceled) return err;
        diagnostic.* = .{ .kind = .output_failure, .option = path, .expected = Diagnostic.describe(err) };
        return error.OutputFailure;
    };
}

fn canonicalOutput(allocator: std.mem.Allocator, io: std.Io, path: []const u8) ![]const u8 {
    const cwd = std.Io.Dir.cwd();
    const stat = cwd.statFile(io, path, .{ .follow_symlinks = false }) catch |err| switch (err) {
        error.FileNotFound => null,
        else => return err,
    };
    if (stat) |existing| {
        if (existing.kind == .directory) return error.IsDir;
        if (existing.kind == .file) return try cwd.realPathFileAlloc(io, path, allocator);
        if (existing.kind != .sym_link) return error.NotRegularFile;
    }

    // Atomic publication replaces the leaf symlink rather than its target.
    // Resolve the parent only for a symlink or a file that does not exist yet.
    const parent = try cwd.realPathFileAlloc(io, std.fs.path.dirname(path) orelse ".", allocator);
    return try std.fs.path.join(allocator, &.{ parent, std.fs.path.basename(path) });
}
