//! Bounded OpenStep property-list reader for project.pbxproj. Values and decoded
//! strings use discovery scratch. Retained metadata must be copied by the caller.
const std = @import("std");
const Self = @This();
pub const Value = std.json.Value;
source: []const u8,
offset: usize = 0,
allocator: std.mem.Allocator,
const Error = std.mem.Allocator.Error || error{InvalidManifest};

pub fn parse(allocator: std.mem.Allocator, source: []const u8) Error!Value {
    var parser: Self = .{ .source = source, .allocator = allocator };
    if (std.mem.startsWith(u8, source, "\xef\xbb\xbf")) parser.offset = 3;
    const result = try parser.value(0);
    try parser.space();
    if (parser.offset != source.len) return error.InvalidManifest;
    return result;
}

fn space(self: *Self) Error!void {
    while (self.offset < self.source.len) {
        if (std.ascii.isWhitespace(self.source[self.offset])) {
            self.offset += 1;
        } else if (std.mem.startsWith(u8, self.source[self.offset..], "//")) {
            self.offset = std.mem.indexOfScalarPos(u8, self.source, self.offset, '\n') orelse self.source.len;
        } else if (std.mem.startsWith(u8, self.source[self.offset..], "/*")) {
            self.offset = (std.mem.indexOfPos(u8, self.source, self.offset + 2, "*/") orelse return error.InvalidManifest) + 2;
        } else break;
    }
}

fn take(self: *Self, byte: u8) Error!bool {
    try self.space();
    if (self.offset == self.source.len or self.source[self.offset] != byte) return false;
    self.offset += 1;
    return true;
}

fn expect(self: *Self, byte: u8) Error!void {
    if (!try self.take(byte)) return error.InvalidManifest;
}

fn value(self: *Self, depth: usize) Error!Value {
    if (depth >= 64) return error.InvalidManifest;
    try self.space();
    if (self.offset == self.source.len) return error.InvalidManifest;
    if (try self.take('{')) {
        var object: std.json.ObjectMap = .empty;
        while (!try self.take('}')) {
            const key = try self.string();
            try self.expect('=');
            const child = try self.value(depth + 1);
            try self.expect(';');
            const entry = try object.getOrPut(self.allocator, key);
            if (entry.found_existing) return error.InvalidManifest;
            entry.value_ptr.* = child;
        }
        return .{ .object = object };
    }
    if (try self.take('(')) {
        var array = std.array_list.Managed(Value).init(self.allocator);
        while (!try self.take(')')) {
            try array.append(try self.value(depth + 1));
            if (try self.take(')')) break;
            try self.expect(',');
        }
        return .{ .array = array };
    }
    return .{ .string = try self.string() };
}

fn string(self: *Self) Error![]const u8 {
    try self.space();
    if (self.offset == self.source.len) return error.InvalidManifest;
    if (self.source[self.offset] == '"') {
        self.offset += 1;
        const start = self.offset;
        var decoded: std.ArrayList(u8) = .empty;
        var escaped = false;
        while (self.offset < self.source.len) {
            var byte = self.source[self.offset];
            self.offset += 1;
            if (byte == '"') return if (escaped) decoded.toOwnedSlice(self.allocator) else self.source[start .. self.offset - 1];
            if (byte == '\\') {
                if (!escaped) try decoded.appendSlice(self.allocator, self.source[start .. self.offset - 1]);
                escaped = true;
                if (self.offset == self.source.len) return error.InvalidManifest;
                byte = self.source[self.offset];
                self.offset += 1;
                byte = switch (byte) {
                    'n' => '\n',
                    'r' => '\r',
                    't' => '\t',
                    '"', '\\' => byte,
                    else => return error.InvalidManifest,
                };
            }
            if (escaped) try decoded.append(self.allocator, byte);
        }
        return error.InvalidManifest;
    }
    const start = self.offset;
    while (self.offset < self.source.len) : (self.offset += 1) {
        const byte = self.source[self.offset];
        if (std.ascii.isWhitespace(byte) or std.mem.indexOfScalar(u8, "{}()=;,", byte) != null) break;
        if (std.mem.startsWith(u8, self.source[self.offset..], "/*") or std.mem.startsWith(u8, self.source[self.offset..], "//")) break;
    }
    if (start == self.offset) return error.InvalidManifest;
    return self.source[start..self.offset];
}
