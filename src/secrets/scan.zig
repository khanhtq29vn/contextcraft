//! Bounded file workers share immutable programs and own all mutable scan state.

const std = @import("std");
const threading = @import("../worker.zig");
const limits = @import("limits.zig");
const regex = @import("regex");
const Detector = @import("Detector.zig");
const Finding = @import("Finding.zig");
const Policy = @import("Policy.zig");
const File = @import("../repo/File.zig");

pub fn parallel(detector: *Detector, backing: std.mem.Allocator, storage: std.mem.Allocator, files: []const File, policy: Policy, requested: usize) ![]const Finding {
    try policy.validate();
    if (requested > threading.max_count) return error.InvalidWorkerCount;
    if (policy.mode == .off) return &.{};
    var bytes: usize = 0;

    for (files) |file| bytes +|= if (file.source) |source| source.len else 0;
    const count = try threading.count(requested, files.len, bytes);
    if (count < 2) return detector.scan(storage, files, policy);

    // Construct mutable scratch before spawning. No allocation failure can leave
    // running threads referring to partially initialized state.
    try detector.prepareWorkers(count - 1);

    var gate: threading.LockedAllocator = .{ .child = backing };
    var shared: Shared = .{ .files = files };
    var workers: [threading.max_count]Worker = undefined;

    for (workers[0..count], 0..) |*worker, i| worker.* = .{
        .detector = detector,
        .scratch = if (i == 0) &detector.scratch else &detector.worker_scratch[i - 1].?,
        .arena = .init(gate.allocator()),
        .policy = policy,
        .shared = &shared,
    };

    defer for (workers[0..count]) |*worker| worker.arena.deinit();

    threading.run(workers[0..count], Worker.run);

    var total: usize = 0;

    for (workers[0..count]) |worker| {
        if (worker.failure) |err| return err;
        total += worker.findings.items.len;
        if (total > limits.max_findings) return error.TooManySecretFindings;
    }

    const matches = try storage.alloc(Finding, total);
    var offset: usize = 0;

    for (workers[0..count]) |worker| {
        @memcpy(matches[offset..][0..worker.findings.items.len], worker.findings.items);
        offset += worker.findings.items.len;
    }

    return Detector.merge(matches);
}

const Shared = struct {
    files: []const File,
    next: std.atomic.Value(usize) = .init(0),
    total: std.atomic.Value(usize) = .init(0),
    cancelled: std.atomic.Value(bool) = .init(false),
};

const Worker = struct {
    detector: *const Detector,
    scratch: *regex.Scratch,
    arena: std.heap.ArenaAllocator,
    policy: Policy,
    shared: *Shared,
    findings: std.ArrayList(Finding) = .empty,
    failure: ?anyerror = null,

    fn run(self: *Worker) void {
        while (!self.shared.cancelled.load(.acquire)) {
            const id = self.shared.next.fetchAdd(1, .monotonic);
            if (id >= self.shared.files.len) break;
            const before = self.findings.items.len;
            self.detector.scanFile(self.scratch, self.arena.allocator(), &self.findings, id, self.shared.files[id], self.policy) catch |err| {
                self.fail(err);
                return;
            };

            const added = self.findings.items.len - before;
            if (self.shared.total.fetchAdd(added, .monotonic) + added > limits.max_findings) {
                self.fail(error.TooManySecretFindings);
                return;
            }
        }
    }

    fn fail(self: *Worker, err: anyerror) void {
        self.failure = err;
        self.shared.cancelled.store(true, .release);
    }
};
