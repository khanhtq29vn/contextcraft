//! Quoted/system include search using explicit roots and literal compile commands.

const std = @import("std");
const Index = @import("../../repo/Index.zig");
const File = @import("../../repo/File.zig");
const common = @import("../../repo/path.zig");
const Options = @import("../../resolve/Options.zig");

pub const IncludeDirectory = struct { path: []const u8, kind: enum { quote, normal, system, after } };
pub const Search = struct { file: ?File.Id, scope: []const u8, directories: []const IncludeDirectory };

const include_flags = [_]struct { []const u8, @FieldType(IncludeDirectory, "kind") }{
    .{ "-iquote", .quote },
    .{ "-isystem", .system },
    .{ "-idirafter", .after },
    .{ "-I", .normal },
    .{ "/I", .normal },
};

pub fn discover(allocator: std.mem.Allocator, sources: []const File, index: *const Index, options: Options) ![]const Search {
    var searches: std.ArrayList(Search) = .empty;

    for (sources, 0..) |source, id| {
        if (!std.mem.eql(u8, std.fs.path.basename(source.path), "compile_commands.json")) continue;
        errdefer @import("../../Diagnostic.zig").set(options.diagnostic, id, .compilation_database);

        const parsed = std.json.parseFromSlice(std.json.Value, allocator, source.source orelse continue, .{}) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return error.InvalidCompilationDatabase,
        };

        defer parsed.deinit();
        if (parsed.value != .array) return error.InvalidCompilationDatabase;

        for (parsed.value.array.items) |item| {
            if (item != .object) return error.InvalidCompilationDatabase;
            const directory = string(item.object.get("directory")) orelse common.directory(source.path);
            const base = try logical(allocator, options.root_path, common.directory(source.path), directory) orelse continue;
            const filename = string(item.object.get("file")) orelse continue;
            const path = try logical(allocator, options.root_path, base, filename) orelse continue;
            var args: std.ArrayList([]const u8) = .empty;
            if (item.object.get("arguments")) |arguments| {
                if (arguments != .array) return error.InvalidCompilationDatabase;

                for (arguments.array.items) |argument| {
                    if (argument != .string) return error.InvalidCompilationDatabase;
                    try args.append(allocator, argument.string);
                }
            } else if (string(item.object.get("command"))) |command| {
                try args.appendSlice(allocator, try shellWords(allocator, command));
            }

            var directories: std.ArrayList(IncludeDirectory) = .empty;
            var i: usize = 0;

            while (i < args.items.len) : (i += 1) {
                const arg = args.items[i];
                var include: ?[]const u8 = null;
                var kind: @FieldType(IncludeDirectory, "kind") = .normal;

                for (include_flags) |entry| {
                    const flag, const flag_kind = entry;
                    if (!std.mem.startsWith(u8, arg, flag)) continue;
                    kind = flag_kind;
                    if (arg.len == flag.len) {
                        i += 1;
                        if (i < args.items.len) include = args.items[i];
                    } else include = arg[flag.len..];
                    break;
                }

                if (include) |value| {
                    if (std.mem.indexOfAny(u8, value, "$`\x00") != null) continue;
                    if (try logical(allocator, options.root_path, base, value)) |resolved| try directories.append(allocator, .{ .path = resolved, .kind = kind });
                }
            }

            try searches.append(allocator, .{ .file = index.get(path), .scope = common.directory(source.path), .directories = try directories.toOwnedSlice(allocator) });
        }
    }

    return searches.toOwnedSlice(allocator);
}

pub fn resolve(allocator: std.mem.Allocator, sources: []const File, index: *const Index, searches: []const Search, options: Options, importer: File.Id, path: []const u8, quoted: bool) !?File.Id {
    if (quoted) {
        if (try common.relative(allocator, common.directory(sources[importer].path), path)) |candidate| {
            if (index.get(candidate)) |target| return target;
        }
    }

    var exact = false;

    for (searches) |search| {
        if (search.file == importer) exact = true;
    }

    // Compiler search classes have fixed precedence, regardless of flag order.
    for ([_]@FieldType(IncludeDirectory, "kind"){ .quote, .normal, .system, .after }) |kind| {
        if (kind == .quote and !quoted) continue;
        if (kind == .normal) {
            for (options.include_directories) |directory| {
                if (try common.relative(allocator, directory, path)) |candidate| {
                    if (index.get(candidate)) |target| return target;
                }
            }
        }

        var found: ?File.Id = null;

        for (searches) |search| {
            if (exact and search.file != importer) continue;
            if (!exact and !common.contains(search.scope, sources[importer].path)) continue;

            for (search.directories) |directory| {
                if (directory.kind != kind) continue;
                const candidate = try common.relative(allocator, directory.path, path) orelse continue;
                if (index.get(candidate)) |target| {
                    if (found != null and found != target) return null;
                    found = target;
                    break;
                }
            }
        }

        if (found != null) return found;
    }

    return null;
}

fn logical(allocator: std.mem.Allocator, root: []const u8, base: []const u8, path: []const u8) !?[]const u8 {
    if (std.fs.path.isAbsolute(path)) {
        if (root.len == 0 or !common.contains(root, path)) return null;

        return common.rootPath(allocator, "", if (path.len == root.len) "." else path[root.len + 1 ..]);
    }

    return common.rootPath(allocator, base, path);
}

fn string(value: ?std.json.Value) ?[]const u8 {
    return if (value) |v| (if (v == .string) v.string else null) else null;
}

fn shellWords(allocator: std.mem.Allocator, source: []const u8) ![]const []const u8 {
    var result: std.ArrayList([]const u8) = .empty;
    var word: std.ArrayList(u8) = .empty;
    var quote: ?u8 = null;
    var i: usize = 0;

    while (i < source.len) : (i += 1) {
        const c = source[i];
        if (quote != null and c == quote.?) {
            quote = null;
            continue;
        }

        if (quote == null and (c == '\'' or c == '"')) {
            quote = c;
            continue;
        }

        if (c == '\\' and i + 1 < source.len and quote != '\'') {
            i += 1;
            try word.append(allocator, source[i]);
        } else if (quote == null and std.ascii.isWhitespace(c)) {
            if (word.items.len > 0) try result.append(allocator, try word.toOwnedSlice(allocator));
        } else try word.append(allocator, c);
    }

    if (quote != null) return &.{};
    if (word.items.len > 0) try result.append(allocator, try word.toOwnedSlice(allocator));

    return result.toOwnedSlice(allocator);
}
