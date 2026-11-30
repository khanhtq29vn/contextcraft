//! Typed, read-only access to sam701/zig-toml documents.
//! Values and decoded strings belong to Document and expire at deinit().

const std = @import("std");
const toml = @import("toml");

pub const Table = toml.Table;
pub const Value = toml.Value;
pub const Document = toml.Parsed(Table);

pub fn parse(allocator: std.mem.Allocator, source: []const u8) error{ OutOfMemory, InvalidManifest }!Document {
    return parsePosition(allocator, source, null);
}

pub fn parsePosition(allocator: std.mem.Allocator, source: []const u8, position: ?*?@import("../Diagnostic.zig").Position) error{ OutOfMemory, InvalidManifest }!Document {
    var parser = toml.Parser(Table).init(allocator);
    defer parser.deinit();

    return parser.parseString(source) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => {
            if (position) |output| {
                if (parser.error_info) |info| switch (info) {
                    .parse => |location| output.* = .{ .line = location.line, .column = location.pos },
                    else => {},
                };
            }

            return error.InvalidManifest;
        },
    };
}

pub fn table(value: ?Value) error{InvalidManifest}!?*const Table {
    const present = value orelse return null;

    return switch (present) {
        .table => |item| item,
        else => error.InvalidManifest,
    };
}

pub fn string(value: ?Value) error{InvalidManifest}!?[]const u8 {
    const present = value orelse return null;

    return switch (present) {
        .string => |item| item,
        else => error.InvalidManifest,
    };
}

pub fn boolean(value: ?Value, default: bool) error{InvalidManifest}!bool {
    const present = value orelse return default;

    return switch (present) {
        .boolean => |item| item,
        else => error.InvalidManifest,
    };
}

pub fn array(value: ?Value) error{InvalidManifest}![]const Value {
    const present = value orelse return &.{};

    return switch (present) {
        .array => |item| item.items,
        else => error.InvalidManifest,
    };
}

/// The array is temporary. Its string slices still borrow the parsed document.
pub fn strings(allocator: std.mem.Allocator, value: ?Value) ![]const []const u8 {
    const items = try array(value);
    const result = try allocator.alloc([]const u8, items.len);
    errdefer allocator.free(result);

    for (items, result) |item, *string_value| {
        string_value.* = try string(item) orelse return error.InvalidManifest;
    }

    return result;
}
