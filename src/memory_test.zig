const std = @import("std");
const cc = @import("contextcraft");
const memory = cc.memory;
const secret = "sensitive-fixture-value";

const Inspect = struct {
    child: std.mem.Allocator,
    header: usize = 0,
    dirty: bool = false,
    releases: usize = 0,
    needle_only: bool = false,

    fn allocator(self: *Inspect) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ra: usize) ?[*]u8 {
        const self: *Inspect = @ptrCast(@alignCast(ctx));
        return self.child.rawAlloc(len, alignment, ra);
    }

    fn resize(_: *anyopaque, _: []u8, _: std.mem.Alignment, _: usize, _: usize) bool {
        return false;
    }

    fn remap(_: *anyopaque, _: []u8, _: std.mem.Alignment, _: usize, _: usize) ?[*]u8 {
        return null;
    }

    fn free(ctx: *anyopaque, bytes: []u8, alignment: std.mem.Alignment, ra: usize) void {
        const self: *Inspect = @ptrCast(@alignCast(ctx));
        self.releases += 1;
        self.dirty = self.dirty or if (self.needle_only)
            std.mem.indexOf(u8, bytes, secret) != null
        else
            !std.mem.allEqual(u8, bytes[@min(self.header, bytes.len)..], 0);
        self.child.rawFree(bytes, alignment, ra);
    }
};

test "byte buffers are zeroed before release, including relocated allocations" {
    var observed: Inspect = .{ .child = std.testing.allocator };
    var wiping: memory.WipingAllocator = .{ .child = observed.allocator() };
    const allocator = wiping.allocator();
    var bytes = try allocator.dupe(u8, secret);
    bytes = try allocator.realloc(bytes, 256);
    @memset(bytes, 123);
    bytes = try allocator.realloc(bytes, 7);
    memory.free(allocator, bytes);
    try std.testing.expect(!observed.dirty);
    try std.testing.expectEqual(@as(usize, 3), observed.releases);
}

test "arena payloads are zeroed before retained reuse and destruction" {
    var observed: Inspect = .{ .child = std.testing.allocator };
    var arena = std.heap.ArenaAllocator.init(observed.allocator());
    const bytes = try arena.allocator().dupe(u8, secret);
    observed.header = @sizeOf(@TypeOf(arena.state.used_list.?.*));
    const before = observed.releases;
    try std.testing.expect(memory.resetArena(&arena, .retain_capacity));
    // No backing allocation was released or moved, so this observation remains
    // inside the retained block. No new object has been allocated over it.
    try std.testing.expectEqual(before, observed.releases);
    try std.testing.expect(std.mem.allEqual(u8, bytes, 0));
    const reused = try arena.allocator().dupe(u8, secret);
    try std.testing.expectEqualStrings(secret, reused);
    const large = try arena.allocator().alloc(u8, 128 * 1024);
    @memset(large, 123);
    memory.deinitArena(&arena);
    try std.testing.expect(!observed.dirty);
    try std.testing.expect(observed.releases > 1);
}

test "analysis failure and destruction wipe copied sources without changing caller input" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, analyze, .{});
}

fn analyze(backing: std.mem.Allocator) !void {
    var observed: Inspect = .{ .child = backing, .needle_only = true };
    defer std.debug.assert(!observed.dirty);
    var analysis = try cc.Analysis.init(observed.allocator(), &.{
        .{ .path = "notes.txt", .source = secret },
        .{ .path = "example.py", .source = "value = '" ++ secret ++ "'\n" },
    });
    analysis.deinit();
    try std.testing.expectEqualStrings("sensitive-fixture-value", secret);
}

test "artifact destruction and scratch reuse wipe unredacted output" {
    var observed: Inspect = .{ .child = std.testing.allocator, .needle_only = true };
    {
        var engine = try cc.Engine.init(observed.allocator());
        defer engine.deinit();
        var analysis = try engine.analyze(&.{.{ .path = "notes.txt", .source = secret }}, .{});
        defer analysis.deinit();
        for (0..3) |_| {
            var artifact = try engine.generate(&analysis, .{ .secrets = .{ .mode = .off } });
            try std.testing.expect(std.mem.indexOf(u8, artifact.content, secret) != null);
            artifact.deinit();
        }
    }
    try std.testing.expect(!observed.dirty);
}

test "new language analysis releases storage at every allocation failure" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, analyzeLanguages, .{});
}

fn analyzeLanguages(backing: std.mem.Allocator) !void {
    var engine = try cc.Engine.init(backing);
    defer engine.deinit();
    var analysis = try engine.analyze(&.{
        .{ .path = "pubspec.yaml", .source = "name: example\ndependencies:\n  helper:\n    path: helper\n" },
        .{ .path = "lib/main.dart", .source = "import 'package:helper/helper.dart';\nString greet() => 'hello';\n" },
        .{ .path = "helper/lib/helper.dart", .source = "const value = 1;" },
        .{ .path = "Module.psd1", .source = "@{ RootModule = 'Module.psm1'; RequiredModules = @(@{ ModuleName = 'Other' }) }" },
        .{ .path = "Module.psm1", .source = ". \"$PSScriptRoot/helper.ps1\"\nfunction Get-Greeting { 'hello' }" },
        .{ .path = "Page.astro", .source = "---\nimport Card from './Card.astro';\n---\n<Card>{[1].map(item => <span>{item}</span>)}</Card>" },
        .{ .path = "Card.astro", .source = "<slot />" },
        .{ .path = "flake.nix", .source = "{ inputs.helper.url = \"path:./helper\"; outputs = { self }: {}; }" },
        .{ .path = "helper/flake.nix", .source = "{ value = import ./other.nix; }" },
    }, .{ .workers = 1 });
    defer analysis.deinit();
}
