//! A small lexer for literal manifest/build metadata. This never evaluates code.
//! Tokens borrow source text. Unsupported expressions remain token sequences.

const std = @import("std");

pub const Token = struct {
    text: []const u8,
    kind: enum { word, string, punctuation },

    pub fn is(self: Token, text: []const u8) bool {
        return std.mem.eql(u8, self.text, text);
    }
};

pub fn lex(allocator: std.mem.Allocator, source: []const u8) ![]const Token {
    var tokens: std.ArrayList(Token) = .empty;
    var i: usize = 0;

    while (i < source.len) {
        const start = i;
        const c = source[i];
        if (c == ' ' or c == '\t' or c == '\r') {
            i += 1;
            continue;
        }

        if (std.mem.startsWith(u8, source[i..], "//")) {
            while (i < source.len and source[i] != '\n') i += 1;
            continue;
        }

        if (std.mem.startsWith(u8, source[i..], "/*")) {
            i += 2;
            var depth: usize = 1;

            while (i < source.len and depth > 0) {
                if (std.mem.startsWith(u8, source[i..], "/*")) {
                    depth += 1;
                    i += 2;
                } else if (std.mem.startsWith(u8, source[i..], "*/")) {
                    depth -= 1;
                    i += 2;
                } else i += 1;
            }

            if (depth != 0) return error.InvalidManifest;
            continue;
        }

        if (c == '"' or c == '\'') {
            const triple = i + 2 < source.len and source[i + 1] == c and source[i + 2] == c;
            const width: usize = if (triple) 3 else 1;
            i += width;
            var closed = false;

            while (i < source.len) {
                if (c == '"' and source[i] == '\\') {
                    i = @min(i + 2, source.len);
                } else if (source[i] == c and (!triple or (i + 2 < source.len and source[i + 1] == c and source[i + 2] == c))) {
                    i += width;
                    closed = true;
                    break;
                } else i += 1;
            }

            if (!closed) return error.InvalidManifest;
            try tokens.append(allocator, .{ .text = source[start..i], .kind = .string });
            continue;
        }

        if (std.ascii.isAlphanumeric(c) or c == '_' or c == '-') {
            i += 1;

            while (i < source.len and (std.ascii.isAlphanumeric(source[i]) or source[i] == '_' or source[i] == '-')) i += 1;
            try tokens.append(allocator, .{ .text = source[start..i], .kind = .word });
        } else {
            i += 1;
            try tokens.append(allocator, .{ .text = source[start..i], .kind = .punctuation });
        }
    }

    return tokens.toOwnedSlice(allocator);
}

pub fn literal(tokens: []const Token) ?[]const u8 {
    const items = trim(tokens);
    if (items.len != 1 or items[0].kind != .string) return null;
    const raw = items[0].text;
    if (raw.len < 2 or std.mem.indexOfAny(u8, raw[1 .. raw.len - 1], "\\\n\r\x00") != null) return null;
    if (raw.len >= 6 and raw[0] == raw[1] and raw[1] == raw[2]) return null;

    return raw[1 .. raw.len - 1];
}

pub fn trim(tokens: []const Token) []const Token {
    var start: usize = 0;
    var end = tokens.len;

    while (start < end and tokens[start].is("\n")) start += 1;

    while (end > start and tokens[end - 1].is("\n")) end -= 1;

    return tokens[start..end];
}

pub fn matching(tokens: []const Token, start: usize) ?usize {
    if (start >= tokens.len) return null;
    const close: []const u8 = if (tokens[start].is("(")) ")" else if (tokens[start].is("[")) "]" else if (tokens[start].is("{")) "}" else return null;
    var depth: usize = 1;

    for (tokens[start + 1 ..], start + 1..) |token, i| {
        if (token.kind != .punctuation) continue;
        if (token.is(tokens[start].text)) depth += 1;
        if (token.is(close)) {
            depth -= 1;
            if (depth == 0) return i;
        }
    }

    return null;
}

pub const Parts = struct {
    tokens: []const Token,
    position: usize = 0,

    pub fn next(self: *Parts) ?[]const Token {
        if (self.position >= self.tokens.len) return null;
        const start = self.position;

        while (self.position < self.tokens.len) {
            const i = self.position;
            self.position += 1;
            if (self.tokens[i].is(",")) return trim(self.tokens[start..i]);
            if (self.tokens[i].is("(") or self.tokens[i].is("[") or self.tokens[i].is("{")) {
                self.position = (matching(self.tokens, i) orelse return null) + 1;
            }
        }

        return trim(self.tokens[start..]);
    }
};

/// Find a literal named argument or Zig struct field at the current nesting level.
pub fn field(tokens: []const Token, name: []const u8) ?[]const Token {
    var parts: Parts = .{ .tokens = tokens };

    while (parts.next()) |part| {
        const offset: usize = if (part.len > 0 and part[0].is(".")) 1 else 0;
        if (part.len >= offset + 3 and part[offset].is(name) and (part[offset + 1].is(":") or part[offset + 1].is("="))) return trim(part[offset + 2 ..]);
    }

    return null;
}

pub fn array(tokens: []const Token) ?[]const Token {
    const items = trim(tokens);
    if (items.len < 2 or !items[0].is("[") or matching(items, 0) != items.len - 1) return null;

    return items[1 .. items.len - 1];
}

pub fn strings(allocator: std.mem.Allocator, tokens: []const Token) ![]const []const u8 {
    const body = array(tokens) orelse return &.{};
    var parts: Parts = .{ .tokens = body };
    var result: std.ArrayList([]const u8) = .empty;

    while (parts.next()) |part| {
        if (part.len == 0) continue;
        const value = literal(part) orelse return &.{};
        try result.append(allocator, value);
    }

    return result.toOwnedSlice(allocator);
}

pub const Call = struct { name: []const u8, arguments: []const Token, end: usize };

pub fn call(tokens: []const Token, start: usize) ?Call {
    if (start + 1 >= tokens.len or tokens[start].kind != .word or !tokens[start + 1].is("(")) return null;
    const end = matching(tokens, start + 1) orelse return null;

    return .{ .name = tokens[start].text, .arguments = tokens[start + 2 .. end], .end = end };
}
