//! Filesystem discovery and bounded source loading, independent of syntax analysis.

const std = @import("std");
const zlob = @import("zlob");
const load = @import("load.zig");
const ignore = @import("ignore.zig");

pub const Options = struct {
    /// Zero selects automatic source-loading parallelism. One forces serial reads.
    workers: usize = 0,

    max_file_size_bytes: usize = 16 * 1024 * 1024,
    respect_gitignore: bool = true,
    include_hidden: bool = true,
    use_default_excludes: bool = true,

    /// Additional exclusions use .gitignore syntax, relative to the scan root.
    /// One pattern per entry. Negations and embedded newlines are not accepted.
    exclude_patterns: []const []const u8 = &.{},

    /// Exact repository-relative paths, skipped before source loading.
    /// Glob characters are literal. Explicit readFiles calls bypass these exclusions.
    exclude_paths: []const []const u8 = &.{},
};

pub const Snapshot = @import("Snapshot.zig");

pub const Omission = Snapshot.Omission;

/// Discover regular files in deterministic path order. Symlinks and special
/// files are not indexed. Traversal errors fail the scan instead of silently
/// returning an incomplete index. Individual read failures become omissions.
pub fn directory(backing: std.mem.Allocator, io: std.Io, root: []const u8, options: Options) !Snapshot {
    try validate(options);
    try validateRoot(root);

    const dir = try std.Io.Dir.cwd().openDir(io, root, .{ .follow_symlinks = false });
    defer dir.close(io);

    const excludes = try ignore.document(backing, options.use_default_excludes, options.exclude_patterns);
    defer backing.free(excludes);

    // A single walker thread also supports non-threadsafe caller allocators.
    var discovered = try zlob.walk.collect(backing, root, .{
        .threads = 1,
        .io = io,
        .sort = true,
        .report_dirs = false,
        .follow_symlinks = false,
        .include_hidden = options.include_hidden,
        .respect_git = options.respect_gitignore,
        .gitignore_parents = true,
        .extra_ignore = excludes,
        .abort_on_error = true,
    });
    defer discovered.deinit();

    const filenames = try backing.alloc([]const u8, discovered.entries.len);
    defer backing.free(filenames);
    var count: usize = 0;

    for (discovered.entries) |entry| {
        if (entry.kind != .file) continue;
        const path = entry.relativePath();
        if (excludedPath(path, options.exclude_paths)) continue;
        filenames[count] = path;
        count += 1;
    }

    if (options.use_default_excludes) count = try ignore.filterGenerated(backing, filenames[0..count]);

    return load.files(backing, io, dir, filenames[0..count], options.max_file_size_bytes, options.workers);
}

/// Load explicit repository-relative paths without applying discovery exclusions.
/// Inputs retain argument order. Missing, unreadable, or nonregular files remain
/// path-only entries with an omission, just like files disappearing during a scan.
pub fn readFiles(backing: std.mem.Allocator, io: std.Io, root: []const u8, filenames: []const []const u8, options: Options) !Snapshot {
    try validate(options);
    try validateRoot(root);
    const dir = try std.Io.Dir.cwd().openDir(io, root, .{ .follow_symlinks = false });
    defer dir.close(io);

    return load.files(backing, io, dir, filenames, options.max_file_size_bytes, options.workers);
}

fn excludedPath(path: []const u8, exclusions: []const []const u8) bool {
    for (exclusions) |excluded| {
        if (std.mem.eql(u8, path, excluded)) return true;
    }

    return false;
}

fn validateRoot(root: []const u8) !void {
    if (root.len == 0 or std.mem.indexOfScalar(u8, root, 0) != null) return error.InvalidPath;
}

fn validate(options: Options) !void {
    if (options.workers > @import("../worker.zig").max_count) return error.InvalidWorkerCount;

    // Leave room for the reader's EOF probe and stay within Tree-sitter's u32 API.
    if (options.max_file_size_bytes >= std.math.maxInt(u32)) return error.InvalidFileSizeLimit;

    for (options.exclude_paths) |path| {
        if (path.len == 0 or std.mem.indexOfScalar(u8, path, 0) != null) return error.InvalidPath;
    }

    for (options.exclude_patterns) |pattern| {
        if (pattern.len == 0 or pattern[0] == '!' or std.mem.indexOfAny(u8, pattern, "\r\n\x00") != null) {
            return error.InvalidExcludePattern;
        }
    }
}
