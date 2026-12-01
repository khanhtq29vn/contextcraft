//! One corpus for syntax, resolution, rendering, CLI, and ownership checks.

const std = @import("std");
const cc = @import("contextcraft");

pub const Source = struct { path: []const u8, source: []const u8 };
pub const Case = struct {
    language: cc.analysis.languages.Id,
    path: []const u8,
    source: []const u8,
    files: []const Source,
    dependencies: []const []const u8,

    pub fn inputs(self: Case, allocator: std.mem.Allocator) ![]cc.Analysis.Input {
        const result = try allocator.alloc(cc.Analysis.Input, self.files.len + 1);
        result[0] = .{ .path = self.path, .source = self.source };

        for (self.files, result[1..]) |file, *input| input.* = .{ .path = file.path, .source = file.source };

        return result;
    }
};

pub fn parse(allocator: std.mem.Allocator) !std.json.Parsed([]const Case) {
    return std.json.parseFromSlice([]const Case, allocator, @embedFile("fixtures/languages.json"), .{});
}
