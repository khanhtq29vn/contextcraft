//! JSON/JSONC values and sanitized input share one owned arena.
//! Parsed.deinit() releases everything. Callers must copy retained model strings.

const std = @import("std");
const memory = @import("../memory.zig");

const Value = std.json.Value;

pub fn parse(backing: std.mem.Allocator, source: []const u8) error{ OutOfMemory, InvalidManifest }!std.json.Parsed(Value) {
    const arena = try backing.create(std.heap.ArenaAllocator);
    arena.* = .init(backing);
    errdefer {
        memory.deinitArena(arena);
        backing.destroy(arena);
    }

    const storage = arena.allocator();
    const clean = try storage.dupe(u8, source);
    var quoted = false;
    var i: usize = 0;

    while (i < clean.len) : (i += 1) {
        if (quoted) {
            if (clean[i] == '\\') {
                i += @intFromBool(i + 1 < clean.len);
            } else if (clean[i] == '"') quoted = false;
            continue;
        }

        if (clean[i] == '"') {
            quoted = true;
            continue;
        }

        if (i + 1 < clean.len and clean[i] == '/' and clean[i + 1] == '/') {
            while (i < clean.len and clean[i] != '\n') : (i += 1) clean[i] = ' ';
        } else if (i + 1 < clean.len and clean[i] == '/' and clean[i + 1] == '*') {
            clean[i] = ' ';
            clean[i + 1] = ' ';
            i += 2;

            while (i + 1 < clean.len and !(clean[i] == '*' and clean[i + 1] == '/')) : (i += 1) {
                if (clean[i] != '\n' and clean[i] != '\r') clean[i] = ' ';
            }

            if (i + 1 >= clean.len) return error.InvalidManifest;
            clean[i] = ' ';
            clean[i + 1] = ' ';
            i += 1;
        }
    }

    quoted = false;
    i = 0;

    while (i < clean.len) : (i += 1) {
        if (quoted) {
            if (clean[i] == '\\') {
                i += @intFromBool(i + 1 < clean.len);
            } else if (clean[i] == '"') quoted = false;
            continue;
        }

        if (clean[i] == '"') {
            quoted = true;
            continue;
        }

        if (clean[i] != ',') continue;
        var next = i + 1;

        while (next < clean.len and std.ascii.isWhitespace(clean[next])) : (next += 1) {}
        if (next < clean.len and (clean[next] == '}' or clean[next] == ']')) clean[i] = ' ';
    }

    const value = std.json.parseFromSliceLeaky(Value, storage, clean, .{}) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.InvalidManifest,
    };

    return .{ .arena = arena, .value = value };
}
