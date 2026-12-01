//! Shared static metadata decoding. Returned model strings must be copied to storage.

const std = @import("std");
pub const path = @import("../repo/path.zig");
const Model = @import("Model.zig");

pub const Value = std.json.Value;

pub fn get(value: Value, key: []const u8) ?Value {
    return if (value == .object) value.object.get(key) else null;
}

pub fn string(value: ?Value) ?[]const u8 {
    const item = value orelse return null;

    return if (item == .string) item.string else null;
}

pub fn array(value: ?Value) []const Value {
    const item = value orelse return &.{};

    return if (item == .array) item.array.items else &.{};
}

pub fn copy(storage: std.mem.Allocator, value: []const u8) ![]const u8 {
    return storage.dupe(u8, value);
}

pub fn strings(storage: std.mem.Allocator, value: ?Value) ![]const []const u8 {
    var result: std.ArrayList([]const u8) = .empty;
    if (string(value)) |text| try result.append(storage, try copy(storage, text)) else for (array(value)) |item| if (string(item)) |text| {
        try result.append(storage, try copy(storage, text));
    };

    return result.toOwnedSlice(storage);
}

pub fn roots(storage: std.mem.Allocator, root: []const u8, relative: []const []const u8) ![]const []const u8 {
    var result: std.ArrayList([]const u8) = .empty;

    for (relative) |value| if (try path.rootPath(storage, root, value)) |normalized| {
        try result.append(storage, normalized);
    };

    return result.toOwnedSlice(storage);
}

pub fn localDependency(storage: std.mem.Allocator, root: []const u8, name: []const u8, specification: []const u8) !Model.Dependency {
    var value = specification;
    var local = false;

    for ([_][]const u8{ "file:", "link:", "path:" }) |prefix| {
        if (std.mem.startsWith(u8, value, prefix)) {
            value = value[prefix.len..];
            local = true;
            break;
        }
    }

    if (std.mem.startsWith(u8, value, "./") or std.mem.startsWith(u8, value, "../")) local = true;
    const normalized = if (local) try path.rootPath(storage, root, value) else null;

    return .{ .alias = try copy(storage, name), .root = normalized orelse "", .local = local and normalized != null };
}
