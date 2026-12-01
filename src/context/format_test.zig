const std = @import("std");
const cc = @import("contextcraft");
const format = cc.context.format;
const file: cc.repo.File = .{ .path = "src/日本語\"<&.txt", .source = null, .language = null };

test "JSON preserves escaped paths and source bytes" {
    const source = "line\n\"quoted\"\t日本語\x00";
    const output = try format.block(std.testing.allocator, file, source, .full, .json);
    defer std.testing.allocator.free(output);
    const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, output, .{});
    defer parsed.deinit();
    try std.testing.expectEqualStrings(file.path, parsed.value.object.get("path").?.string);
    try std.testing.expectEqualStrings(source, parsed.value.object.get("content").?.string);
}

fn renderMarkdown(allocator: std.mem.Allocator) !void {
    const output = try format.block(allocator, file, "before\n````\nafter", .full, .markdown);
    defer allocator.free(output);
    try std.testing.expect(std.mem.indexOf(u8, output, "`````\n") != null);
}

test "Markdown fences survive embedded fences and allocation failures" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, renderMarkdown, .{});
}

test "XML escapes markup and rejects invalid characters" {
    const output = try format.block(std.testing.allocator, file, "<&>\"", .full, .xml);
    defer std.testing.allocator.free(output);
    try std.testing.expect(std.mem.indexOf(u8, output, "&lt;&amp;&gt;") != null);
    try std.testing.expectError(error.InvalidXmlCharacter, format.block(std.testing.allocator, file, "\x00", .full, .xml));
    try std.testing.expectError(error.InvalidUtf8, format.block(std.testing.allocator, file, "\xff", .full, .json));
}
