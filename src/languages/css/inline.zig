//! Scan CSS declaration attributes without manufacturing a stylesheet or shifting spans.

const std = @import("std");
const ts = @import("tree_sitter");
const Context = @import("../../analysis/ReferenceContext.zig");
const node = @import("../../syntax/node.zig");
const paths = @import("paths.zig");

pub fn collect(c: *Context, origin: ts.TSNode, text: []const u8) !void {
    var i: usize = 0;
    while (i < text.len) {
        if (text[i] == '\'' or text[i] == '"') {
            i = quotedEnd(text, i);
            continue;
        }
        if (std.mem.startsWith(u8, text[i..], "/*")) {
            const end = std.mem.indexOfPos(u8, text, i + 2, "*/") orelse return;
            i = end + 2;
            continue;
        }
        if (!std.ascii.isAlphabetic(text[i]) and text[i] != '-') {
            i += 1;
            continue;
        }
        const start = i;
        while (i < text.len and (std.ascii.isAlphanumeric(text[i]) or text[i] == '-' or text[i] == '_')) i += 1;
        const name = text[start..i];
        while (i < text.len and std.ascii.isWhitespace(text[i])) i += 1;
        if (i == text.len or text[i] != '(') continue;
        if (std.ascii.eqlIgnoreCase(name, "url")) {
            i += 1;
            const value_start = i;
            while (i < text.len and text[i] != ')') {
                if (text[i] == '\'' or text[i] == '"') i = quotedEnd(text, i) else if (text[i] == '\\' and i + 1 < text.len) i += 2 else i += 1;
            }
            if (i == text.len) return;
            try emit(c, origin, text[value_start..i]);
            i += 1;
        } else if (std.ascii.eqlIgnoreCase(name, "image-set") or std.ascii.eqlIgnoreCase(name, "-webkit-image-set")) {
            // Direct strings are images. Nested url() calls are scanned normally.
            var j = i + 1;
            var depth: usize = 1;
            var first = true;
            while (j < text.len and depth > 0) {
                const byte = text[j];
                if (byte == '\'' or byte == '"') {
                    const end = quotedEnd(text, j);
                    if (depth == 1 and first) try emit(c, origin, text[j..end]);
                    j = end;
                    first = false;
                    continue;
                }
                if (byte == '(') depth += 1;
                if (byte == ')') depth -= 1;
                if (depth == 1 and byte == ',') first = true else if (!std.ascii.isWhitespace(byte)) first = false;
                j += 1;
            }
            i += 1;
        } else i += 1;
    }
}

fn quotedEnd(text: []const u8, start: usize) usize {
    var i = start + 1;
    while (i < text.len) {
        if (text[i] == text[start]) return i + 1;
        if (text[i] == '\\' and i + 1 < text.len) i += 2 else i += 1;
    }
    return text.len;
}

fn emit(c: *Context, origin: ts.TSNode, raw: []const u8) !void {
    if (std.mem.indexOfAny(u8, raw, "${}()") != null) return c.dynamic(origin);
    const path = try paths.decode(c, raw) orelse return c.dynamic(origin);
    try c.emit(.{ .kind = .asset, .name = path, .span = node.span(origin), .mode = .file });
}
