const std = @import("std");

pub fn prefix(base: []const u8, value: []const u8, separator: u8) bool {
    return base.len > 0 and (std.mem.eql(u8, base, value) or (value.len > base.len and std.mem.startsWith(u8, value, base) and value[base.len] == separator));
}

pub fn replace(allocator: std.mem.Allocator, value: []const u8, from: u8, to: u8) ![]const u8 {
    const result = try allocator.dupe(u8, value);
    std.mem.replaceScalar(u8, result, from, to);

    return result;
}

pub fn capture(pattern: []const u8, value: []const u8) ?[]const u8 {
    const star = std.mem.indexOfScalar(u8, pattern, '*') orelse return if (std.mem.eql(u8, pattern, value)) "" else null;
    const tail = pattern[star + 1 ..];
    if (value.len < star + tail.len or !std.mem.startsWith(u8, value, pattern[0..star]) or !std.mem.endsWith(u8, value, tail)) return null;

    return value[star .. value.len - tail.len];
}

pub fn substitute(allocator: std.mem.Allocator, pattern: []const u8, value: []const u8) ![]const u8 {
    const star = std.mem.indexOfScalar(u8, pattern, '*') orelse return pattern;

    return std.fmt.allocPrint(allocator, "{s}{s}{s}", .{ pattern[0..star], value, pattern[star + 1 ..] });
}

pub fn decodePath(allocator: std.mem.Allocator, value: []const u8) !?[]const u8 {
    if (std.mem.indexOfScalar(u8, value, '%') == null) return value;
    var decoded: std.ArrayList(u8) = .empty;
    var i: usize = 0;

    while (i < value.len) : (i += 1) {
        if (value[i] != '%') {
            try decoded.append(allocator, value[i]);
            continue;
        }

        if (i + 2 >= value.len) return null;
        const byte = std.fmt.parseInt(u8, value[i + 1 .. i + 3], 16) catch return null;
        if (byte == 0) return null;
        try decoded.append(allocator, byte);
        i += 2;
    }

    return try decoded.toOwnedSlice(allocator);
}
