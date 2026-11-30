//! Default exclusions for Java dependencies and generated files.

pub const patterns =
    \\**/*.class
    \\**/*.jar
    \\**/.gradle/
;

const std = @import("std");

pub fn generatedDirectories(filename: []const u8) []const []const u8 {
    if (std.mem.eql(u8, filename, "build.gradle") or std.mem.eql(u8, filename, "build.gradle.kts")) return &.{"build"};
    if (std.mem.eql(u8, filename, "pom.xml")) return &.{"target"};

    return &.{};
}
