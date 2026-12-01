//! JSON configuration is explicit and strict: unknown keys are errors.

const std = @import("std");
const memory = @import("memory.zig");

pub const Format = enum { markdown, xml, json };
const Config = @This();

secrets: @import("secrets/Policy.zig") = .{},
analysis_workers: usize = 0,
budget_tokens: usize = 16_000,
focus_query: []const u8 = "",
focus_files: []const []const u8 = &.{},
output_format: Format = .markdown,
tokenizer_encoding: @import("quicktok").Encoding = .cl100k_base,
max_tier: @import("context/tiers.zig").Level = .full,
max_file_size_bytes: usize = 16 * 1024 * 1024,
respect_gitignore: bool = true,
include_hidden: bool = true,
use_default_excludes: bool = true,
exclude_patterns: []const []const u8 = &.{},
exclude_paths: []const []const u8 = &.{},
include_directories: []const []const u8 = &.{},

pub fn validate(self: Config) !void {
    try self.secrets.validate();
    if (self.analysis_workers > @import("worker.zig").max_count) return error.InvalidWorkerCount;

    if (self.budget_tokens == 0) return error.InvalidTokenBudget;
    if (self.max_file_size_bytes >= std.math.maxInt(u32)) return error.InvalidFileSizeLimit;
}

pub fn scanOptions(self: Config) @import("repo/scan.zig").Options {
    return .{ .workers = self.analysis_workers, .max_file_size_bytes = self.max_file_size_bytes, .respect_gitignore = self.respect_gitignore, .include_hidden = self.include_hidden, .use_default_excludes = self.use_default_excludes, .exclude_patterns = self.exclude_patterns, .exclude_paths = self.exclude_paths };
}

/// The returned Parsed owns all strings and must outlive use of its Config.
pub fn parse(allocator: std.mem.Allocator, source: []const u8) !std.json.Parsed(Config) {
    const arena = try allocator.create(std.heap.ArenaAllocator);
    arena.* = .init(allocator);
    errdefer {
        memory.deinitArena(arena);
        allocator.destroy(arena);
    }
    const value = try std.json.parseFromSliceLeaky(Config, arena.allocator(), source, .{ .allocate = .alloc_always });
    try value.validate();

    return .{ .arena = arena, .value = value };
}
