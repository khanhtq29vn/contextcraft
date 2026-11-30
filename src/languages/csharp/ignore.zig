//! Generated directories are relative to the C# project manifest.

const std = @import("std");

pub fn generatedDirectories(filename: []const u8) []const []const u8 {
    return if (std.mem.eql(u8, std.fs.path.extension(filename), ".csproj")) &.{ "bin", "obj" } else &.{};
}
