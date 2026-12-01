const std = @import("std");
const path = @import("contextcraft").repo.path;

test "logical paths cannot escape the repository" {
    for ([_][]const u8{ "../outside", "/absolute", "C:\\file", "a\\b", "a\x00b", "" }) |input| {
        try std.testing.expectEqual(null, try path.normalize(std.testing.allocator, "", input));
    }
    const normalized = (try path.normalize(std.testing.allocator, "src/auth", ".././日本語.py")).?;
    defer std.testing.allocator.free(normalized);
    try std.testing.expectEqualStrings("src/日本語.py", normalized);
}

test "directory containment respects component boundaries" {
    try std.testing.expect(path.contains("src/auth", "src/auth/login.py"));
    try std.testing.expect(!path.contains("src/auth", "src/authentication.py"));
    try std.testing.expect(!path.contains("src/auth", "src/authz/login.py"));
}
