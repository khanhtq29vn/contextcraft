//! Bounded syntax workers. Compiled queries are shared read-only. Native parsers,
//! scratch storage, and retained result arenas belong to individual workers.

const std = @import("std");
const memory = @import("../memory.zig");
const threading = @import("../worker.zig");
const Parser = @import("Parser.zig");
const File = @import("../repo/File.zig");
const Diagnostic = @import("../Diagnostic.zig");
const Options = @import("../resolve/Options.zig");

const Pool = @This();

parsers: [threading.max_count - 1]?Parser = @splat(null),

pub fn deinit(self: *Pool) void {
    for (&self.parsers) |*parser| if (parser.*) |*value| value.deinit();
    self.* = undefined;
}

/// Returned arenas must be owned by Analysis. On failure all worker storage is
/// released here. Input paths and sources remain owned by the caller.
pub fn analyze(self: *Pool, primary: *Parser, backing: std.mem.Allocator, storage: std.mem.Allocator, sources: []File, options: Options) ![]std.heap.ArenaAllocator {
    var readable: usize = 0;
    var bytes: usize = 0;

    for (sources) |file| {
        if (file.language != null and file.source != null) {
            readable += 1;
            bytes +|= file.source.?.len;
        }
    }

    const count = try threading.count(options.workers, readable, bytes);
    if (count < 2) return serial(primary, backing, storage, sources, options);

    // Compile once before any thread starts. Secondary parsers never mutate or
    // free these query handles, and the primary outlives every worker.
    for (sources) |file| if (file.source != null) {
        if (file.language) |language| try primary.prepareSource(language, file.source orelse "");
    };

    for (self.parsers[0 .. count - 1]) |*parser| {
        if (parser.* == null) parser.* = try Parser.init();
        parser.*.?.shareQueries(primary);
    }

    var gate: threading.LockedAllocator = .{ .child = backing };
    const arenas = try storage.alloc(std.heap.ArenaAllocator, count);

    for (arenas) |*arena| arena.* = .init(gate.allocator());
    // Rebind after joining: no returned owner retains a pointer to the gate.
    errdefer for (arenas) |*arena| memory.deinitArena(arena);
    var shared: Shared = .{ .sources = sources };
    var workers: [threading.max_count]Worker = undefined;

    for (0..count) |i| workers[i] = .{
        .parser = if (i == 0) primary else &self.parsers[i - 1].?,
        .retained = &arenas[i],
        .backing = gate.allocator(),
        .shared = &shared,
    };

    threading.run(workers[0..count], Worker.run);

    for (arenas) |*arena| arena.child_allocator = backing;

    var failed: ?*const Worker = null;

    for (workers[0..count]) |*worker| {
        if (worker.failure != null and (failed == null or worker.error_file < failed.?.error_file)) failed = worker;
    }

    if (failed) |worker| {
        Diagnostic.set(options.diagnostic, worker.error_file, .syntax);

        return worker.failure.?;
    }

    return arenas;
}

fn serial(parser: *Parser, backing: std.mem.Allocator, storage: std.mem.Allocator, sources: []File, options: Options) ![]std.heap.ArenaAllocator {
    var scratch = std.heap.ArenaAllocator.init(backing);
    defer memory.deinitArena(&scratch);

    for (sources, 0..) |*file, id| {
        const source = file.source orelse continue;
        const language = file.language orelse continue;
        const result = parser.analyze(storage, scratch.allocator(), language, source) catch |err| {
            Diagnostic.set(options.diagnostic, id, .syntax);

            return err;
        };

        file.outline = result.outline;
        file.references = result.references;
        file.definitions = result.definitions;
        _ = memory.resetArena(&scratch, .retain_capacity);
    }

    return &.{};
}

const Shared = struct {
    sources: []File,
    next: std.atomic.Value(usize) = .init(0),
    cancelled: std.atomic.Value(bool) = .init(false),
};

const Worker = struct {
    parser: *Parser,
    retained: *std.heap.ArenaAllocator,
    backing: std.mem.Allocator,
    shared: *Shared,
    failure: ?Parser.Error = null,
    error_file: usize = 0,

    fn run(self: *Worker) void {
        var scratch = std.heap.ArenaAllocator.init(self.backing);
        defer memory.deinitArena(&scratch);

        while (!self.shared.cancelled.load(.acquire)) {
            const id = self.shared.next.fetchAdd(1, .monotonic);
            if (id >= self.shared.sources.len) break;
            const file = &self.shared.sources[id];
            const source = file.source orelse continue;
            const language = file.language orelse continue;
            const result = self.parser.analyze(self.retained.allocator(), scratch.allocator(), language, source) catch |err| {
                self.failure = err;
                self.error_file = id;
                self.shared.cancelled.store(true, .release);
                return;
            };

            file.outline = result.outline;
            file.references = result.references;
            file.definitions = result.definitions;
            _ = memory.resetArena(&scratch, .retain_capacity);
        }
    }
};
