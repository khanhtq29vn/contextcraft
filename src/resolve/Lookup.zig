//! Scratch-only indexes. Keys borrow immutable source paths and declaration names.

const std = @import("std");
const File = @import("../repo/File.zig");
const paths = @import("../repo/path.zig");
const Language = @import("../languages/registry.zig").Id;
const Family = @import("../analysis/references.zig").ImportKind;

const Lookup = @This();
const Posting = std.ArrayList(File.Id);
const registry = @import("../languages/registry.zig");
const UsingIndex = @import("../languages/csharp/UsingIndex.zig");

const Directory = struct { language: Language, path: []const u8 };
const Symbol = struct { family: Family, name: []const u8, namespace: bool = false };

const DirectoryContext = struct {
    pub fn hash(_: @This(), key: Directory) u64 {
        return std.hash.Wyhash.hash(@intCast(@backingInt(key.language)), key.path);
    }

    pub fn eql(_: @This(), a: Directory, b: Directory) bool {
        return a.language == b.language and std.mem.eql(u8, a.path, b.path);
    }
};

const SymbolContext = struct {
    pub fn hash(_: @This(), key: Symbol) u64 {
        const seed: u64 = @intCast(@backingInt(key.family));

        return std.hash.Wyhash.hash(seed * 2 + @intFromBool(key.namespace), key.name);
    }

    pub fn eql(_: @This(), a: Symbol, b: Symbol) bool {
        return a.family == b.family and a.namespace == b.namespace and std.mem.eql(u8, a.name, b.name);
    }
};

directories: std.HashMapUnmanaged(Directory, Posting, DirectoryContext, 80) = .empty,
csharp: UsingIndex = .{},
docker: @import("../languages/dockerfile/IgnoreIndex.zig") = .{},
symbols: std.HashMapUnmanaged(Symbol, Posting, SymbolContext, 80) = .empty,

pub fn init(allocator: std.mem.Allocator, sources: []const File) !Lookup {
    var result: Lookup = .{};

    for (sources, 0..) |file, id| {
        const language = file.language orelse continue;
        try result.csharp.collect(allocator, file, id);

        // Only directory-based resolvers need these postings.
        if (registry.get(language).directory_peers) {
            try put(allocator, &result.directories, Directory{ .language = language, .path = paths.directory(file.path) }, id);
        }

        const info = registry.symbolInfo(language) orelse continue;

        for (file.definitions) |definition| {
            const name = definition.name;
            if (info.namespace_symbols or definition.kind != .namespace) {
                try put(allocator, &result.symbols, Symbol{ .family = info.family, .name = name }, id);
            }
            if (info.unqualified) {
                if (std.mem.lastIndexOfScalar(u8, name, '.')) |dot| try put(allocator, &result.symbols, Symbol{ .family = info.family, .name = name[dot + 1 ..] }, id);
            } else if (info.namespaces) {
                if (definition.kind != .namespace) {
                    if (std.mem.lastIndexOfScalar(u8, name, '.')) |dot| {
                        try put(allocator, &result.symbols, Symbol{ .family = info.family, .name = name[0..dot], .namespace = true }, id);
                    }
                }

                if (definition.kind == .namespace) try put(allocator, &result.symbols, Symbol{ .family = info.family, .name = name, .namespace = true }, id);
            }
        }
    }

    result.docker = try @import("../languages/dockerfile/IgnoreIndex.zig").init(allocator, sources);
    return result;
}

pub fn directoryFiles(self: *const Lookup, language: Language, directory: []const u8) []const File.Id {
    const posting = self.directories.get(.{ .language = language, .path = directory }) orelse return &.{};

    return posting.items;
}

pub fn symbolFiles(self: *const Lookup, family: Family, name: []const u8, namespace: bool) ?[]const File.Id {
    const posting = self.symbols.get(.{ .family = family, .name = name, .namespace = namespace }) orelse return null;

    return posting.items;
}

fn put(allocator: std.mem.Allocator, map: anytype, key: anytype, id: File.Id) !void {
    const entry = try map.getOrPut(allocator, key);
    if (!entry.found_existing) entry.value_ptr.* = .empty;
    if (entry.value_ptr.items.len == 0 or entry.value_ptr.items[entry.value_ptr.items.len - 1] != id) try entry.value_ptr.append(allocator, id);
}
