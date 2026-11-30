//! Read literal XML element text without expanding entities.

const std = @import("std");

pub fn value(source: []const u8, name: []const u8) ?[]const u8 {
    var i: usize = 0;

    while (std.mem.indexOfScalarPos(u8, source, i, '<')) |start| {
        const end = std.mem.indexOfScalarPos(u8, source, start, '>') orelse return null;
        i = end + 1;
        if (!std.mem.eql(u8, source[start + 1 .. end], name)) continue;
        const close = std.mem.indexOfScalarPos(u8, source, i, '<') orelse return null;
        const text = std.mem.trim(u8, source[i..close], " \t\r\n");
        if (std.mem.indexOfAny(u8, text, "&$\x00") != null) return null;

        return text;
    }

    return null;
}

/// A non-owning tag reader for literal project metadata. Comments are skipped.
pub const Tag = struct {
    name: []const u8,
    attributes: []const u8,
    closing: bool,
    empty: bool,

    pub fn attribute(self: Tag, key: []const u8) ?[]const u8 {
        var i: usize = 0;
        while (i < self.attributes.len) {
            while (i < self.attributes.len and std.ascii.isWhitespace(self.attributes[i])) i += 1;
            const start = i;
            while (i < self.attributes.len and !std.ascii.isWhitespace(self.attributes[i]) and self.attributes[i] != '=') i += 1;
            const name = self.attributes[start..i];
            while (i < self.attributes.len and std.ascii.isWhitespace(self.attributes[i])) i += 1;
            if (i == self.attributes.len or self.attributes[i] != '=') return null;
            i += 1;
            while (i < self.attributes.len and std.ascii.isWhitespace(self.attributes[i])) i += 1;
            if (i == self.attributes.len or (self.attributes[i] != '\'' and self.attributes[i] != '"')) return null;
            const quote = self.attributes[i];
            i += 1;
            const value_start = i;
            while (i < self.attributes.len and self.attributes[i] != quote) i += 1;
            if (i == self.attributes.len) return null;
            const result = self.attributes[value_start..i];
            i += 1;
            if (std.mem.eql(u8, key, name)) return result;
        }
        return null;
    }
};

pub const Tags = struct {
    source: []const u8,
    offset: usize = 0,

    pub fn next(self: *Tags) ?Tag {
        while (std.mem.indexOfScalarPos(u8, self.source, self.offset, '<')) |start| {
            if (std.mem.startsWith(u8, self.source[start..], "<!--")) {
                const end = std.mem.indexOfPos(u8, self.source, start + 4, "-->") orelse return null;
                self.offset = end + 3;
                continue;
            }
            if (std.mem.startsWith(u8, self.source[start..], "<![CDATA[")) {
                const end = std.mem.indexOfPos(u8, self.source, start + 9, "]]>") orelse return null;
                self.offset = end + 3;
                continue;
            }
            var i = start + 1;
            var quote: ?u8 = null;
            while (i < self.source.len) : (i += 1) {
                const byte = self.source[i];
                if (quote) |q| {
                    if (byte == q) quote = null;
                } else if (byte == '\'' or byte == '"') {
                    quote = byte;
                } else if (byte == '>') break;
            }
            if (i == self.source.len) return null;
            self.offset = i + 1;
            var body = std.mem.trim(u8, self.source[start + 1 .. i], " \t\r\n");
            if (body.len == 0 or body[0] == '!' or body[0] == '?') continue;
            const closing = body[0] == '/';
            if (closing) body = body[1..];
            const empty = std.mem.endsWith(u8, body, "/");
            if (empty) body = std.mem.trimEnd(u8, body[0 .. body.len - 1], " \t\r\n");
            const end = std.mem.indexOfAny(u8, body, " \t\r\n") orelse body.len;
            return .{ .name = body[0..end], .attributes = body[end..], .closing = closing, .empty = empty };
        }
        return null;
    }
};
