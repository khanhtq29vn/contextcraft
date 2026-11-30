//! Docker ignore files are compiled once per analysis, never read from outside it.
const std = @import("std");
const File = @import("../../repo/File.zig");
const path = @import("../../repo/path.zig");
const Pattern = @import("../../repo/PathPattern.zig");
const Self = @This();
const Rule = struct { pattern: Pattern, include: bool };
pub const Rules = struct {
    available: bool = true,
    items: []const Rule = &.{},

    pub fn excludes(self: Rules, name: []const u8) bool {
        var excluded = false;
        for (self.items) |rule| {
            if (rule.pattern.matchesAncestor(name)) excluded = !rule.include;
        }
        return excluded;
    }
};
entries: std.AutoHashMapUnmanaged(File.Id, Rules) = .empty,

pub fn init(scratch: std.mem.Allocator, sources: []const File) !Self {
    var result: Self = .{};
    var needed = false;
    for (sources) |file| {
        if (file.language == .dockerfile and path.directory(file.path).len == 0) {
            needed = true;
            break;
        }
    }
    if (!needed) return result;
    var metadata: std.StringHashMapUnmanaged(File.Id) = .empty;
    for (sources, 0..) |file, id| {
        if (std.mem.endsWith(u8, file.path, ".dockerignore")) try metadata.put(scratch, file.path, id);
    }
    for (sources, 0..) |file, id| {
        if (file.language != .dockerfile or path.directory(file.path).len != 0) continue;
        const specific = try std.fmt.allocPrint(scratch, "{s}.dockerignore", .{file.path});
        const ignore_id = metadata.get(specific) orelse metadata.get(".dockerignore") orelse continue;
        const rules = if (sources[ignore_id].source) |source| try parse(scratch, source) else Rules{ .available = false };
        try result.entries.put(scratch, id, rules);
    }
    return result;
}

fn parse(scratch: std.mem.Allocator, source: []const u8) !Rules {
    var rules: std.ArrayList(Rule) = .empty;
    const content = if (std.mem.startsWith(u8, source, "\xef\xbb\xbf")) source[3..] else source;
    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw| {
        if (std.mem.startsWith(u8, raw, "#")) continue;
        var name = std.mem.trim(u8, raw, " \t\r");
        const include = std.mem.startsWith(u8, name, "!");
        if (include) name = std.mem.trim(u8, name[1..], " \t");
        name = std.mem.trim(u8, name, "/");
        if (name.len == 0 or std.mem.eql(u8, name, ".")) continue;
        const normalized = try path.normalize(scratch, "", name) orelse return .{ .available = false };
        const pattern = try Pattern.init(scratch, normalized);
        try rules.append(scratch, .{ .pattern = pattern, .include = include });
    }
    return .{ .items = try rules.toOwnedSlice(scratch) };
}
