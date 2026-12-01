//! Common exclusions and manifest-scoped generated directories.

const std = @import("std");
const languages = @import("../languages/ignore.zig");

const common =
    \\.git/
    \\.hg/
    \\.svn/
    \\.jj/
    \\.cache/
    \\.DS_Store
    \\**/__MACOSX/
    \\**/.AppleDouble/
    \\**/Thumbs.db
    \\**/ehthumbs.db
    \\**/[Dd]esktop.ini
    \\**/.agent/
    \\**/.agents/
    \\**/.claude/
    \\**/.codex/
    \\**/.continue/
    \\**/.cursor/
    \\**/.gemini/
    \\**/.windsurf/
    \\**/.aider.chat.history.md
    \\**/.aider.input.history
    \\**/.aider.llm.history
    \\**/.aider.tags.cache.v*/
;

pub const defaults = common ++ "\n" ++ languages.patterns;

pub fn document(backing: std.mem.Allocator, use_defaults: bool, patterns: []const []const u8) ![]u8 {
    var result: std.ArrayList(u8) = .empty;
    errdefer result.deinit(backing);

    if (use_defaults) try result.appendSlice(backing, defaults);

    for (patterns) |pattern| {
        try result.appendSlice(backing, pattern);
        try result.append(backing, '\n');
    }

    return result.toOwnedSlice(backing);
}

/// Compact borrowed paths in place before source loading. Only generated child
/// directories beside an existing manifest are excluded. Temporary keys stay local.
pub fn filterGenerated(backing: std.mem.Allocator, filenames: [][]const u8) !usize {
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const scratch = arena.allocator();
    var directories: std.StringHashMapUnmanaged(void) = .empty;

    for (filenames) |filename| {
        const root = std.fs.path.dirname(filename) orelse "";

        for (languages.generatedDirectories(std.fs.path.basename(filename))) |name| {
            const path = try std.fs.path.join(scratch, &.{ root, name });
            try directories.put(scratch, path, {});
        }
    }

    if (directories.count() == 0) return filenames.len;
    var count: usize = 0;

    for (filenames) |filename| {
        var parent = std.fs.path.dirname(filename);
        var excluded = false;

        while (parent) |directory| : (parent = std.fs.path.dirname(directory)) {
            if (directories.contains(directory)) {
                excluded = true;
                break;
            }
        }

        if (excluded) continue;
        filenames[count] = filename;
        count += 1;
    }

    return count;
}
