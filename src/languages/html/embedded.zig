//! Literal script/style attributes shared by HTML-based component grammars.

const std = @import("std");
const ts = @import("tree_sitter");
const Id = @import("../registry.zig").Id;
const Segment = @import("../embedded.zig").Segment;
const node = @import("../../syntax/node.zig");

pub const dependencies = [_]Id{ .javascript, .typescript, .tsx, .json, .css, .scss };

pub fn segment(current: ts.TSNode, name: []const u8, source: []const u8) ?Segment {
    const style = std.mem.eql(u8, name, "embedded.style");
    if (!style and !std.mem.eql(u8, name, "embedded.script")) return null;
    const range = node.span(current);
    const parent = ts.ts_node_parent(current);
    const header = source[ts.ts_node_start_byte(parent)..range.start];
    const id = language(header, style) orelse return null;

    return .{ .language = id, .span = range };
}

pub fn language(header: []const u8, style: bool) ?Id {
    var selected: ?Id = if (style) .css else .javascript;
    var explicit: ?Id = null;
    var has_explicit = false;
    var i: usize = 0;

    while (i < header.len and header[i] != '<') : (i += 1) {}
    if (i < header.len) i += 1;

    while (i < header.len and !space(header[i]) and header[i] != '>') : (i += 1) {}
    while (i < header.len) {
        while (i < header.len and space(header[i])) : (i += 1) {}
        if (i == header.len or header[i] == '>' or header[i] == '/') break;
        const start = i;

        while (i < header.len and !space(header[i]) and header[i] != '=' and header[i] != '>') : (i += 1) {}
        const name = header[start..i];

        while (i < header.len and space(header[i])) : (i += 1) {}
        if (i == header.len or header[i] != '=') continue;
        i += 1;

        while (i < header.len and space(header[i])) : (i += 1) {}
        if (i == header.len) break;
        const quote = header[i];
        const quoted = quote == '\'' or quote == '"';
        if (quoted) i += 1;
        const value_start = i;

        while (i < header.len and (if (quoted) header[i] != quote else !space(header[i]) and header[i] != '>')) : (i += 1) {}
        const value = header[value_start..i];
        if (quoted and i < header.len) i += 1;
        if (std.ascii.eqlIgnoreCase(name, "lang")) {
            explicit = declared(value, style);
            has_explicit = true;
        } else if (!style and std.ascii.eqlIgnoreCase(name, "type")) {
            selected = declared(value, false);
        }
    }

    return if (has_explicit) explicit else selected;
}

fn declared(value: []const u8, style: bool) ?Id {
    if (style) {
        if (std.ascii.eqlIgnoreCase(value, "css") or std.ascii.eqlIgnoreCase(value, "text/css")) return .css;
        if (std.ascii.eqlIgnoreCase(value, "scss") or std.ascii.eqlIgnoreCase(value, "text/scss")) return .scss;

        return null;
    }

    for ([_][]const u8{ "js", "javascript", "module", "text/javascript", "application/javascript", "text/babel" }) |name| {
        if (std.ascii.eqlIgnoreCase(value, name)) return .javascript;
    }

    for ([_][]const u8{ "ts", "typescript", "text/typescript", "application/typescript" }) |name| {
        if (std.ascii.eqlIgnoreCase(value, name)) return .typescript;
    }

    if (std.ascii.eqlIgnoreCase(value, "tsx")) return .tsx;
    if (std.ascii.eqlIgnoreCase(value, "json") or std.ascii.eqlIgnoreCase(value, "application/json") or std.ascii.eqlIgnoreCase(value, "application/ld+json")) return .json;

    return null;
}

fn space(byte: u8) bool {
    return byte == ' ' or byte == '\t' or byte == '\r' or byte == '\n';
}
