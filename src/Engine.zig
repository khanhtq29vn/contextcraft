//! Reusable engine with bounded syntax workers and independently owned results.

const std = @import("std");
const Pool = @import("analysis/Pool.zig");
const Parser = @import("analysis/Parser.zig");
const Analysis = @import("analysis/Analysis.zig");
const Snapshot = @import("repo/Snapshot.zig");
const Config = @import("Config.zig");
const secrets = @import("secrets.zig");
const context = @import("context.zig");
const quicktok = @import("quicktok");

const Engine = @This();

backing: std.mem.Allocator,
parser: Parser,
workers: Pool = .{},
tokenizer: ?quicktok.Tokenizer = null,
encoding: ?quicktok.Encoding = null,
detector: ?secrets.Detector = null,
generation_scratch: context.Scratch,

/// The backing allocator must outlive the Engine and every returned result.
/// Move-only. Methods and deinit require exclusive access. Concurrent callers
/// should use separate engines. Generation scratch retains at most 8 MiB
/// between calls. Returned results never borrow that scratch.
pub fn init(backing: std.mem.Allocator) !Engine {
    return .{
        .backing = backing,
        .parser = try Parser.init(),
        .generation_scratch = .init(backing, context.Scratch.retained_limit),
    };
}

pub fn deinit(self: *Engine) void {
    self.generation_scratch.deinit();
    if (self.tokenizer) |*tokenizer| tokenizer.deinit();
    if (self.detector) |*detector| detector.deinit();
    self.workers.deinit();
    self.parser.deinit();
    self.* = undefined;
}

pub fn analyze(self: *Engine, inputs: []const Analysis.Input, options: Analysis.Options) Analysis.Error!Analysis {
    return Analysis.initWithPool(self.backing, inputs, options, &self.parser, &self.workers);
}

/// Transfers the snapshot on success. Leaves it owned by the caller on failure.
pub fn analyzeSnapshot(self: *Engine, snapshot: *Snapshot, options: Analysis.Options) Analysis.Error!Analysis {
    return Analysis.fromSnapshot(snapshot, options, &self.parser, &self.workers);
}

pub fn generate(self: *Engine, analysis: *const Analysis, config: Config) !context.Artifact {
    try config.validate();
    if (self.encoding != config.tokenizer_encoding) {
        // Construct first so failure leaves the existing tokenizer usable.
        const replacement = try quicktok.Tokenizer.init(config.tokenizer_encoding);
        if (self.tokenizer) |*tokenizer| tokenizer.deinit();
        self.tokenizer = replacement;
        self.encoding = config.tokenizer_encoding;
    }

    if (config.secrets.mode != .off and self.detector == null) self.detector = try secrets.Detector.init(self.backing);

    defer self.generation_scratch.reset();

    return context.generateWithScratch(self.backing, analysis, config, &self.tokenizer.?, if (self.detector) |*detector| detector else null, &self.generation_scratch);
}
