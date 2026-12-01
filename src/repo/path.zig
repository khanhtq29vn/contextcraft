const std = @import("std");

pub fn directory(path: []const u8) []const u8 {
    return if (std.mem.lastIndexOfScalar(u8, path, '/')) |slash| path[0..slash] else "";
}

pub fn contains(root: []const u8, path: []const u8) bool {
    return root.len == 0 or std.mem.eql(u8, root, path) or
        (path.len > root.len and std.mem.startsWith(u8, path, root) and path[root.len] == '/');
}

pub fn rootPath(allocator: std.mem.Allocator, base: []const u8, path: []const u8) !?[]const u8 {
    return normalizePath(allocator, base, path, true);
}

pub const relative = normalize;

/// Normalize logical repository paths without filesystem access. Absolute paths,
/// platform-specific separators, and paths escaping the root are rejected.
/// Returned bytes belong to `allocator`.
pub fn normalize(allocator: std.mem.Allocator, base: []const u8, path: []const u8) !?[]const u8 {
    return normalizePath(allocator, base, path, false);
}

fn normalizePath(allocator: std.mem.Allocator, base: []const u8, path: []const u8, allow_root: bool) !?[]const u8 {
    if (path.len == 0 or path[0] == '/' or std.mem.indexOfAny(u8, path, "\\:\x00") != null) return null;

    var output: std.ArrayList(u8) = .empty;
    defer output.deinit(allocator);

    for ([_][]const u8{ base, path }) |part| {
        var components = std.mem.splitScalar(u8, part, '/');

        while (components.next()) |component| {
            if (component.len == 0 or std.mem.eql(u8, component, ".")) continue;

            if (std.mem.eql(u8, component, "..")) {
                if (output.items.len == 0) return null;
                const end = std.mem.lastIndexOfScalar(u8, output.items, '/') orelse 0;
                output.shrinkRetainingCapacity(end);
                continue;
            }

            if (output.items.len > 0) try output.append(allocator, '/');
            try output.appendSlice(allocator, component);
        }
    }

    if (output.items.len == 0 and !allow_root) return null;

    return try output.toOwnedSlice(allocator);
}
