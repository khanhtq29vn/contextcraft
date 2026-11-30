const std = @import("std");
const cc = @import("contextcraft");

test "artifacts own their data across scratch reuse and analysis teardown" {
    var engine = try cc.Engine.init(std.testing.allocator);
    defer engine.deinit();
    var analysis = try engine.analyze(&.{.{ .path = "hello.py", .source = "def hello():\n    return 'world'\n" }}, .{});
    var first = try engine.generate(&analysis, .{ .secrets = .{ .mode = .off } });
    defer first.deinit();
    var second = try engine.generate(&analysis, .{ .budget_tokens = 80, .secrets = .{ .mode = .off } });
    defer second.deinit();
    analysis.deinit();
    try std.testing.expect(std.mem.indexOf(u8, first.content, "world") != null);
    try std.testing.expect(second.tokens <= 80);
    try std.testing.expectEqual(@as(usize, 1), first.selection.len);
}
