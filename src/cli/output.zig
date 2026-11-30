//! Publish complete artifacts with a same-directory atomic replacement.

const std = @import("std");

pub fn write(io: std.Io, path: []const u8, content: []const u8) !void {
    const directory = std.Io.Dir.cwd();
    const permissions: ?std.Io.File.Permissions = if (directory.statFile(io, path, .{ .follow_symlinks = false })) |stat|
        (if (stat.kind == .file) stat.permissions else null)
    else |err| switch (err) {
        error.FileNotFound => null,
        else => return err,
    };

    var pending = try directory.createFileAtomic(io, path, .{ .replace = true, .permissions = permissions orelse .default_file });
    defer pending.deinit(io);

    // Restore permission bits that the process umask may have removed.
    if (permissions) |mode| try pending.file.setPermissions(io, mode);

    try pending.file.writeStreamingAll(io, content);
    try pending.replace(io);
}
