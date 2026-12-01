//! The orchestration layer owns results. Individual stages remain usable alone.

const std = @import("std");
const memory = @import("memory.zig");
const Analysis = @import("analysis/Analysis.zig");
const secrets = @import("secrets.zig");
const Config = @import("Config.zig");
const rank = @import("graph/rank.zig");
pub const tiers = @import("context/tiers.zig");
const Tokenizer = @import("quicktok").Tokenizer;

pub const budget = @import("context/budget.zig");
pub const format = @import("context/format.zig");
pub const Artifact = @import("context/Artifact.zig");
pub const Scratch = @import("context/Scratch.zig");

pub fn generate(backing: std.mem.Allocator, analysis: *const Analysis, config: Config) !Artifact {
    try config.validate();
    var tokenizer = try Tokenizer.init(config.tokenizer_encoding);
    defer tokenizer.deinit();

    return generateWithTokenizer(backing, analysis, config, &tokenizer);
}

/// Tokenizer must use config.tokenizer_encoding and requires exclusive access.
pub fn generateWithTokenizer(backing: std.mem.Allocator, analysis: *const Analysis, config: Config, tokenizer: *Tokenizer) !Artifact {
    try config.validate();
    if (config.secrets.mode == .off) return generateProtected(backing, analysis, config, tokenizer, null);
    var detector = try secrets.Detector.init(backing);
    defer detector.deinit();

    return generateProtected(backing, analysis, config, tokenizer, &detector);
}

/// One-shot generation with an existing detector. Null requires secrets off.
pub fn generateProtected(backing: std.mem.Allocator, analysis: *const Analysis, config: Config, tokenizer: *Tokenizer, detector: ?*secrets.Detector) !Artifact {
    var scratch = Scratch.init(backing, 0);
    defer scratch.deinit();

    return generateWithScratch(backing, analysis, config, tokenizer, detector, &scratch);
}

/// Scratch requires exclusive access and must be reset or deinitialized after
/// return, including errors. Returned artifacts own every result buffer.
pub fn generateWithScratch(backing: std.mem.Allocator, analysis: *const Analysis, config: Config, tokenizer: *Tokenizer, detector: ?*secrets.Detector, temporary: *Scratch) !Artifact {
    try config.validate();
    var arena = std.heap.ArenaAllocator.init(backing);
    errdefer memory.deinitArena(&arena);
    const storage = arena.allocator();
    const scratch = temporary.operation.allocator();

    const findings = scan: {
        if (config.secrets.mode == .off) break :scan &.{};

        const scanner = detector orelse return error.SecretDetectorRequired;

        // One-shot calls release regex worker buffers before ranking and rendering.
        defer if (temporary.limit == 0) scanner.releaseWorkers();
        break :scan try scanner.scanParallel(backing, scratch, analysis.files, config.secrets, config.analysis_workers);
    };

    if (config.secrets.mode == .block and findings.len > 0) return error.SecretsDetected;

    const sources = try secrets.redact.prepare(scratch, analysis.files, findings);
    const scores = try rank.scoreWithScratch(scratch, temporary.ranking.allocator(), sources, analysis.graph, config);
    temporary.resetRanking();

    const content = try tiers.build(scratch, backing, sources, config.max_tier);
    const selected = try budget.allocate(scratch, backing, sources, content, scores, tokenizer, config);

    errdefer memory.free(backing, selected.content);

    const owned_selection = try storage.dupe(tiers.Level, selected.selection);
    const owned_scores = try storage.dupe(f64, scores);
    const owned_findings = try storage.dupe(secrets.Finding, findings);

    // Finish every allocation before copying arena state into the returned owner.
    return .{
        .arena = arena,
        .content = selected.content,
        .tokens = selected.tokens,
        .selection = owned_selection,
        .scores = owned_scores,
        .listing_count = selected.listing_count,
        .findings = owned_findings,
    };
}
