//! Phase timings for a real repository. Use ReleaseFast for performance comparisons.

const std = @import("std");
const cc = @import("contextcraft");

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len > 3) return error.InvalidArguments;
    const root = if (args.len > 1) args[1] else ".";
    const iterations = if (args.len > 2) try std.fmt.parseInt(usize, args[2], 10) else 3;
    if (iterations == 0) return error.InvalidIterations;
    const absolute_root = try std.Io.Dir.cwd().realPathFileAlloc(init.io, root, init.gpa);
    defer init.gpa.free(absolute_root);
    var engine = try cc.Engine.init(init.gpa);
    defer engine.deinit();

    for (0..iterations) |iteration| {
        const start = std.Io.Timestamp.now(init.io, .awake);
        var snapshot = try cc.repo.scan.directory(init.gpa, init.io, root, .{});
        defer snapshot.deinit();
        const scanned = std.Io.Timestamp.now(init.io, .awake);
        var analysis = try engine.analyzeSnapshot(&snapshot, .{ .root_path = absolute_root });
        defer analysis.deinit();
        const analyzed = std.Io.Timestamp.now(init.io, .awake);
        var artifact = try engine.generate(&analysis, .{ .budget_tokens = 8000 });
        defer artifact.deinit();
        const generated = std.Io.Timestamp.now(init.io, .awake);
        std.debug.print("iteration={d} files={d} edges={d} tokens={d} scan_us={d} analysis_us={d} context_us={d}\n", .{
            iteration + 1,                              analysis.files.len,                            analysis.graph.edges.len,                        artifact.tokens,
            start.durationTo(scanned).toMicroseconds(), scanned.durationTo(analyzed).toMicroseconds(), analyzed.durationTo(generated).toMicroseconds(),
        });
    }
}
