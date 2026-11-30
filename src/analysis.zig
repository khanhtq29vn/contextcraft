//! Syntax analysis produces spans and references, never retained native nodes.

const std = @import("std");
pub const Analysis = @import("analysis/Analysis.zig");
pub const Parser = @import("analysis/Parser.zig");
pub const languages = @import("languages/registry.zig");
pub const Definition = @import("analysis/Definition.zig");
pub const references = @import("analysis/references.zig");
pub const Outline = @import("analysis/Outline.zig");

pub const Span = Outline.Span;
pub const render = @import("analysis/Outline.zig").render;
pub const Tier = @import("analysis/Outline.zig").Tier;

/// Convenience entrypoint. Use Parser or Engine to reuse native resources.
pub fn analyze(storage: std.mem.Allocator, scratch: std.mem.Allocator, language: languages.Id, source: []const u8) Parser.Error!Parser.Result {
    var parser = try Parser.init();
    defer parser.deinit();

    return parser.analyze(storage, scratch, language, source);
}
