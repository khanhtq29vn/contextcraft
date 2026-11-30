const std = @import("std");
const cc = @import("contextcraft");
const Args = @import("Args.zig");

pub const Location = struct { line: u64, column: u64 };

pub fn resolvePath(allocator: std.mem.Allocator, options: Args, root: []const u8) !?[]const u8 {
    if (options.no_config) return null;
    if (options.config_path) |explicit| return explicit;

    return try std.fs.path.join(allocator, &.{ root, ".contextcraft.json" });
}

/// Decoded strings and merged arrays use allocator, which must be an arena.
pub fn load(allocator: std.mem.Allocator, io: std.Io, options: Args, config_path: ?[]const u8, location: *?Location) !cc.Config {
    var config = try loadFile(allocator, io, options, config_path, location);
    config.exclude_patterns = try std.mem.concat(allocator, []const u8, &.{ config.exclude_patterns, options.excludes });
    config.focus_files = try std.mem.concat(allocator, []const u8, &.{ config.focus_files, options.focus_files });
    config.include_directories = try std.mem.concat(allocator, []const u8, &.{ config.include_directories, options.include_directories });
    if (options.budget_tokens) |value| config.budget_tokens = value;
    if (options.max_file_size_bytes) |value| config.max_file_size_bytes = value;
    if (options.focus_query) |value| config.focus_query = value;
    if (options.output_format) |value| config.output_format = value;
    if (options.tokenizer_encoding) |value| config.tokenizer_encoding = value;
    if (options.max_tier) |value| config.max_tier = value;
    if (options.respect_gitignore) |value| config.respect_gitignore = value;
    if (options.use_default_excludes) |value| config.use_default_excludes = value;
    if (options.include_hidden) |value| config.include_hidden = value;
    if (options.secret_mode) |value| config.secrets.mode = value;
    config.secrets.allow_paths = try std.mem.concat(allocator, []const u8, &.{ config.secrets.allow_paths, options.secret_allow_paths });
    if (options.analysis_workers) |value| config.analysis_workers = value;
    try config.validate();

    return config;
}

fn loadFile(allocator: std.mem.Allocator, io: std.Io, options: Args, config_path: ?[]const u8, location: *?Location) !cc.Config {
    const filename = config_path orelse return .{};
    const source = std.Io.Dir.cwd().readFileAlloc(io, filename, allocator, .limited(1024 * 1024)) catch |err| switch (err) {
        error.FileNotFound => if (options.config_path == null) return .{} else return err,
        else => return err,
    };

    var scanner = std.json.Scanner.initCompleteInput(allocator, source);
    defer scanner.deinit();
    var diagnostic: std.json.Diagnostics = .{};
    scanner.enableDiagnostics(&diagnostic);

    return std.json.parseFromTokenSourceLeaky(cc.Config, allocator, &scanner, .{ .allocate = .alloc_always }) catch |err| {
        location.* = .{ .line = diagnostic.getLine(), .column = diagnostic.getColumn() };
        return err;
    };
}
