//! Compiled, platform-independent repository globs. Storage uses resolution scratch.
const std = @import("std");
const zlob = @import("zlob");
const path = @import("path.zig");
const Self = @This();
const flags: zlob.ZlobFlags = .{ .doublestar_recursive = true, .noescape = true };
compiled: zlob.CompiledPattern,
root: bool,

pub fn init(allocator: std.mem.Allocator, pattern: []const u8) !Self {
    return .{ .compiled = try zlob.CompiledPattern.compilePathname(allocator, pattern, flags), .root = pattern.len == 0 };
}

pub fn matches(self: *const Self, name: []const u8) bool {
    return if (self.root) name.len == 0 else self.compiled.matches(name, flags);
}

pub fn matchesAncestor(self: *const Self, name: []const u8) bool {
    var current = name;
    while (true) {
        if (self.matches(current)) return true;
        if (current.len == 0) return false;
        current = path.directory(current);
    }
}
