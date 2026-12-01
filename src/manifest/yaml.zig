//! Decode literal YAML metadata with zig-yaml. Returned values own arena storage.
//! Parser trees and diagnostics stay inside parse(). Decoded names use result storage.

const std = @import("std");
const memory = @import("../memory.zig");
const yaml = @import("yaml");
const Tree = yaml.Tree;
const Value = std.json.Value;
const Error = error{ OutOfMemory, InvalidManifest };

/// The result uses storage, which must be an arena. Tags and aliases are not executed.
pub fn parse(storage: std.mem.Allocator, source: []const u8) Error!Value {
    if (source.len > std.math.maxInt(u32) or !std.unicode.utf8ValidateSlice(source)) return error.InvalidManifest;
    var arena = std.heap.ArenaAllocator.init(storage);
    defer memory.deinitArena(&arena);
    const scratch = arena.allocator();
    var parser = try yaml.Parser.init(scratch, source);
    defer parser.deinit(scratch);
    parser.parse(scratch) catch |err| return manifestError(err);
    var tree = try parser.toOwnedTree(scratch);
    defer tree.deinit(scratch);
    if (tree.docs.len == 0) return .null;
    if (tree.docs.len != 1) return error.InvalidManifest;

    return decode(storage, tree, tree.docs[0], 0);
}

fn manifestError(err: anyerror) Error {
    return if (err == error.OutOfMemory) error.OutOfMemory else error.InvalidManifest;
}

fn decode(storage: std.mem.Allocator, tree: Tree, node: Tree.Node.Index, depth: usize) Error!Value {
    if (depth > 64) return error.InvalidManifest;
    const data = tree.nodeData(node);
    return switch (tree.nodeTag(node)) {
        .doc => if (data.maybe_node.unwrap()) |child| decode(storage, tree, child, depth + 1) else .null,
        .doc_with_directive => if (data.doc_with_directive.maybe_node.unwrap()) |child| decode(storage, tree, child, depth + 1) else .null,
        .value => blk: {
            const raw = tree.nodeScope(node).rawString(tree);
            if (std.mem.eql(u8, raw, "~") or std.ascii.eqlIgnoreCase(raw, "null")) break :blk .null;
            break :blk .{ .string = try storage.dupe(u8, raw) };
        },
        .string_value => .{ .string = try storage.dupe(u8, data.string.slice(tree)) },
        .map_single => blk: {
            var object: std.json.ObjectMap = .empty;
            try entry(storage, tree, &object, data.map.key, data.map.maybe_node, depth);
            break :blk .{ .object = object };
        },
        .map_many => blk: {
            var object: std.json.ObjectMap = .empty;
            const map = tree.extraData(Tree.Map, data.extra);
            var offset = map.end;
            for (0..map.data.map_len) |_| {
                const item = tree.extraData(Tree.Map.Entry, offset);
                offset = item.end;
                try entry(storage, tree, &object, item.data.key, item.data.maybe_node, depth);
            }
            break :blk .{ .object = object };
        },
        .list_empty => .{ .array = .init(storage) },
        .list_one => blk: {
            var list: std.array_list.Managed(Value) = .init(storage);
            try list.append(try decode(storage, tree, data.node, depth + 1));
            break :blk .{ .array = list };
        },
        .list_two => blk: {
            var list: std.array_list.Managed(Value) = .init(storage);
            try list.append(try decode(storage, tree, data.list.el1, depth + 1));
            try list.append(try decode(storage, tree, data.list.el2, depth + 1));
            break :blk .{ .array = list };
        },
        .list_many => blk: {
            var list: std.array_list.Managed(Value) = .init(storage);
            const items = tree.extraData(Tree.List, data.extra);
            var offset = items.end;
            try list.ensureTotalCapacity(items.data.list_len);
            for (0..items.data.list_len) |_| {
                const item = tree.extraData(Tree.List.Entry, offset);
                offset = item.end;
                list.appendAssumeCapacity(try decode(storage, tree, item.data.node, depth + 1));
            }
            break :blk .{ .array = list };
        },
    };
}

fn entry(storage: std.mem.Allocator, tree: Tree, object: *std.json.ObjectMap, key_token: yaml.Token.Index, value: Tree.Node.OptionalIndex, depth: usize) Error!void {
    const raw = tree.rawString(key_token, key_token);
    const key = if (raw.len > 0 and raw[0] == '"') blk: {
        break :blk std.json.parseFromSliceLeaky([]const u8, storage, raw, .{ .allocate = .alloc_always }) catch |err| return manifestError(err);
    } else if (raw.len >= 2 and raw[0] == '\'')
        try std.mem.replaceOwned(u8, storage, raw[1 .. raw.len - 1], "''", "'")
    else
        try storage.dupe(u8, raw);
    if (object.contains(key)) return error.InvalidManifest;
    try object.put(storage, key, if (value.unwrap()) |child| try decode(storage, tree, child, depth + 1) else .null);
}
