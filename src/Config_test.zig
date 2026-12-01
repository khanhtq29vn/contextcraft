const std = @import("std");
const Config = @import("contextcraft").Config;

test "configuration rejects unknown fields and invalid limits" {
    try std.testing.expectError(error.UnknownField, Config.parse(std.testing.allocator, "{\"budegt_tokens\":100}"));
    try std.testing.expectError(error.InvalidTokenBudget, Config.parse(std.testing.allocator, "{\"budget_tokens\":0}"));
}

fn parseOwned(allocator: std.mem.Allocator) !void {
    var source = "{\"focus_query\":\"auth\"}".*;
    const parsed = try Config.parse(allocator, &source);
    defer parsed.deinit();
    @memset(&source, 'x');
    try std.testing.expectEqualStrings("auth", parsed.value.focus_query);
}

test "parsed configuration owns strings and cleans up allocation failures" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, parseOwned, .{});
}
