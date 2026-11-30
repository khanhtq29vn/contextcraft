//! One literal pass gates all regex rules. ASCII folding can admit extra rules,
//! but the exact regex still decides whether a secret exists.

const std = @import("std");
const literals = @import("regex").literals;
const rules = @import("rules.zig");

const KeywordIndex = @This();
const all_rules: u64 = std.math.maxInt(u64) >> (64 - rules.definitions.len);

bytes: []align(64) u8,
aho: literals.AhoCorasick,
teddy: ?literals.Teddy,

const keyword_metadata = blk: {
    if (rules.definitions.len > 64) @compileError("Secret rule masks need a wider integer");
    var count: usize = 0;

    for (rules.definitions) |rule| {
        for (rule.keywords) |keyword| {
            if (keyword.len >= 2) count += 1;
        }
    }

    var patterns: [count]literals.Pattern = undefined;
    var index: usize = 0;
    var always: u64 = 0;

    for (rules.definitions, 0..) |rule, id| {
        const bit = @as(u64, 1) << @intCast(id);
        if (rule.keywords.len == 0) always |= bit;

        for (rule.keywords) |keyword| {
            // Tiny ubiquitous keywords such as '.' and ':' need no search.
            if (keyword.len < 2) {
                always |= bit;
            } else {
                patterns[index] = .{ .bytes = keyword, .id = @intCast(id) };
                index += 1;
            }
        }
    }

    const Metadata = struct { patterns: [count]literals.Pattern, always: u64 };
    break :blk Metadata{ .patterns = patterns, .always = always };
};

pub fn init(backing: std.mem.Allocator) !KeywordIndex {
    var temporary = std.heap.ArenaAllocator.init(backing);
    defer temporary.deinit();
    const scratch = temporary.allocator();
    const patterns = &keyword_metadata.patterns;

    const aho_bytes = try build(literals.AhoCorasick, scratch, patterns);
    const use_teddy = literals.simd.has_shuffle and patterns.len > 0 and patterns.len <= literals.teddy.max_patterns;
    const teddy_bytes: []const u8 = if (use_teddy) try build(literals.Teddy, scratch, patterns) else &.{};
    const teddy_offset = std.mem.alignForward(usize, aho_bytes.len, 64);
    const bytes = try backing.alignedAlloc(u8, .@"64", teddy_offset + teddy_bytes.len);
    errdefer backing.free(bytes);
    @memcpy(bytes[0..aho_bytes.len], aho_bytes);
    @memcpy(bytes[teddy_offset..], teddy_bytes);

    return .{
        .bytes = bytes,
        .aho = literals.AhoCorasick.load(bytes[0..aho_bytes.len]) catch return error.InvalidSecretRule,
        .teddy = if (use_teddy) literals.Teddy.load(bytes[teddy_offset..]) catch return error.InvalidSecretRule else null,
    };
}

pub fn deinit(self: *KeywordIndex, backing: std.mem.Allocator) void {
    backing.free(self.bytes);
    self.* = undefined;
}

pub fn candidates(self: *const KeywordIndex, source: []const u8) u64 {
    var scan: Scan = .{ .mask = keyword_metadata.always };

    if (self.teddy) |*search| {
        const finished = search.scan(source, &scan, foundTeddy);
        if (finished or scan.mask == all_rules) return scan.mask;

        // Teddy visits starts in order. Resume at the current start so overlapping
        // keywords and other patterns at that position remain covered.
        _ = self.aho.scanAll(source[scan.restart..], &scan.mask, found);
    } else {
        _ = self.aho.scanAll(source, &scan.mask, found);
    }

    return scan.mask;
}

const Scan = struct {
    mask: u64,
    matches: usize = 0,
    restart: usize = 0,
};

fn foundTeddy(scan: *Scan, match: literals.Match) bool {
    scan.mask |= @as(u64, 1) << @intCast(match.pattern);
    if (scan.mask == all_rules) return false;
    scan.matches += 1;
    scan.restart = match.start;

    // Many verified matches can cost more than the automaton's byte transitions.
    // Switch only after enough evidence, at more than one match per 16 bytes.
    return scan.matches < 64 or scan.matches <= match.start / 16;
}

fn found(mask: *u64, match: literals.Match) bool {
    mask.* |= @as(u64, 1) << @intCast(match.pattern);

    return true;
}

fn build(comptime Engine: type, scratch: std.mem.Allocator, patterns: []const literals.Pattern) ![]const u8 {
    const built = Engine.build(scratch, patterns, .{ .ascii_case_insensitive = true }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.InvalidSecretRule,
    };

    return built.bytes;
}
