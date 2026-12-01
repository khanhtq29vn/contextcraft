const std = @import("std");
const cc = @import("contextcraft");

test "Xcode workspace references retain explicit project membership" {
    var analysis = try cc.Analysis.init(std.testing.allocator, &.{
        .{ .path = "App.xcodeproj/project.pbxproj", .source = @embedFile("fixtures/xcode/App.xcodeproj/project.pbxproj") },
        .{ .path = "Lib/Lib.xcodeproj/project.pbxproj", .source = @embedFile("fixtures/xcode/Lib/Lib.xcodeproj/project.pbxproj") },
        .{ .path = "Demo.xcworkspace/contents.xcworkspacedata", .source = @embedFile("fixtures/xcode/Demo.xcworkspace/contents.xcworkspacedata") },
        .{ .path = "App/Main.swift", .source = @embedFile("fixtures/xcode/App/Main.swift") },
        .{ .path = "App/Peer.swift", .source = @embedFile("fixtures/xcode/App/Peer.swift") },
        .{ .path = "Lib/Core.swift", .source = @embedFile("fixtures/xcode/Lib/Core.swift") },
        .{ .path = "Shared/Utility.swift", .source = @embedFile("fixtures/xcode/Shared/Utility.swift") },
        .{ .path = "Shared/Excluded.swift", .source = @embedFile("fixtures/xcode/Shared/Excluded.swift") },
    });
    defer analysis.deinit();
    try std.testing.expectEqual(@as(usize, 2), analysis.projects.projects.len);
    try std.testing.expectEqual(@as(usize, 1), analysis.projects.workspaces.len);
    try std.testing.expectEqual(@as(usize, 2), analysis.projects.workspaces[0].members.len);
}
