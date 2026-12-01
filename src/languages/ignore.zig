//! Combine registered language rules once. Discovery applies them centrally.

const std = @import("std");
const registry = @import("registry.zig");
const java = @import("java/ignore.zig");
const csharp = @import("csharp/ignore.zig");

pub const patterns = blk: {
    @setEvalBranchQuota(10000);
    var result: []const u8 = "";

    for (registry.descriptors, 0..) |descriptor, id| {
        if (descriptor.ignore_patterns.len == 0) continue;
        var duplicate = false;

        for (registry.descriptors[0..id]) |previous| {
            if (std.mem.eql(u8, previous.ignore_patterns, descriptor.ignore_patterns)) {
                duplicate = true;
                break;
            }
        }

        if (!duplicate) result = result ++ descriptor.ignore_patterns ++ "\n";
    }

    break :blk result;
};

/// Names of generated child directories beside a recognized manifest.
pub fn generatedDirectories(filename: []const u8) []const []const u8 {
    if (std.mem.eql(u8, filename, "pubspec.yaml")) return &.{"build"};

    const directories = java.generatedDirectories(filename);
    if (directories.len > 0) return directories;

    return csharp.generatedDirectories(filename);
}
