//! Serialization owns framing and escaping. Selection owns fidelity decisions.

const std = @import("std");
const memory = @import("../memory.zig");
const File = @import("../repo/File.zig");
const tiers = @import("tiers.zig");
const Format = @import("../Config.zig").Format;
const xml = @import("xml.zig");

pub fn render(allocator: std.mem.Allocator, sources: []const File, content: []const tiers.FileTiers, selection: []const tiers.Level, listing_count: usize, format: Format) ![]u8 {
    var wiping: memory.WipingAllocator = .{ .child = allocator };
    var output: std.Io.Writer.Allocating = .init(wiping.allocator());
    defer output.deinit();
    const written = switch (format) {
        inline else => |selected_format| writeArtifact(&output.writer, sources, content, selection, listing_count, selected_format),
    };
    written catch |err| switch (err) {
        error.WriteFailed => return error.OutOfMemory,
        else => return err,
    };

    return output.toOwnedSlice();
}

/// Exact framed block costs are hints for allocation. Whole-artifact counts are
/// authoritative because BPE token counts are not additive across boundaries.
pub fn block(allocator: std.mem.Allocator, file: File, content: []const u8, level: tiers.Level, format: Format) ![]u8 {
    var wiping: memory.WipingAllocator = .{ .child = allocator };
    var output: std.Io.Writer.Allocating = .init(wiping.allocator());
    defer output.deinit();
    const written = switch (format) {
        inline else => |selected_format| writeBlock(&output.writer, file, content, level, selected_format),
    };
    written catch |err| switch (err) {
        error.WriteFailed => return error.OutOfMemory,
        else => return err,
    };

    return output.toOwnedSlice();
}

fn writeArtifact(writer: *std.Io.Writer, sources: []const File, content: []const tiers.FileTiers, selection: []const tiers.Level, listing_count: usize, comptime format: Format) !void {
    switch (format) {
        .markdown => try writer.writeAll("# Repository context\n\n## Files\n\n"),
        .json => try writer.writeAll("{\"files\":["),
        .xml => try writer.writeAll("<context><files>"),
    }

    for (sources[0..listing_count], 0..) |file, i| {
        if (!std.unicode.utf8ValidateSlice(file.path)) return error.InvalidUtf8;

        switch (format) {
            .markdown => {
                try writer.writeAll("- ");
                try std.json.Stringify.value(file.path, .{}, writer);
                try writer.writeByte('\n');
            },
            .json => {
                if (i > 0) try writer.writeByte(',');
                try std.json.Stringify.value(file.path, .{}, writer);
            },
            .xml => {
                try writer.writeAll("<file path=\"");
                try xml.escape(writer, file.path);
                try writer.writeAll("\"/>");
            },
        }
    }

    switch (format) {
        .markdown => {},
        .json => try writer.writeAll("],\"context\":["),
        .xml => try writer.writeAll("</files>"),
    }

    var first = true;

    for (sources, content, selection) |file, rendered, level| {
        if (level == .tree) continue;
        const source = rendered.content[@backingInt(level)] orelse return error.UnavailableTier;
        if (format == .json and !first) try writer.writeByte(',');
        first = false;
        try writeBlock(writer, file, source, level, format);
    }

    switch (format) {
        .markdown => {},
        .json => try writer.writeAll("]}\n"),
        .xml => try writer.writeAll("</context>\n"),
    }
}

fn writeBlock(writer: *std.Io.Writer, file: File, content: []const u8, level: tiers.Level, comptime format: Format) !void {
    if (!std.unicode.utf8ValidateSlice(file.path) or !std.unicode.utf8ValidateSlice(content)) return error.InvalidUtf8;
    const language: ?[]const u8 = if (file.language) |id| @tagName(id) else null;

    switch (format) {
        .json => try std.json.Stringify.value(.{ .path = file.path, .language = language, .tier = level.label(), .content = content }, .{}, writer),
        .xml => {
            try writer.writeAll("<source path=\"");
            try xml.escape(writer, file.path);
            try writer.print("\" tier=\"{s}\" language=\"{s}\">", .{ level.label(), language orelse "" });
            try xml.escape(writer, content);
            try writer.writeAll("</source>");
        },
        .markdown => {
            try writer.writeAll("\n## ");
            try std.json.Stringify.value(file.path, .{}, writer);
            try writer.print(" ({s})\n\n", .{level.label()});
            var longest: usize = 0;
            var run: usize = 0;

            for (content) |byte| {
                run = if (byte == '`') run + 1 else 0;
                longest = @max(longest, run);
            }

            const width = @max(3, longest + 1);

            for (0..width) |_| try writer.writeByte('`');
            try writer.print("{s}\n{s}", .{ language orelse "", content });
            if (content.len == 0 or content[content.len - 1] != '\n') try writer.writeByte('\n');

            for (0..width) |_| try writer.writeByte('`');
            try writer.writeByte('\n');
        },
    }
}
