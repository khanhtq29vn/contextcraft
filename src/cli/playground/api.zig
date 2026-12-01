//! Playground responses contain protected output and metadata, never raw sources.

const std = @import("std");
const cc = @import("contextcraft");

pub const Settings = struct {
    budget_tokens: usize,
    focus_query: []const u8,
    output_format: cc.Config.Format,
    tokenizer_encoding: cc.tokenizer.Encoding,
    max_tier: cc.context.tiers.Level,

    pub fn from(config: cc.Config) Settings {
        return .{
            .budget_tokens = config.budget_tokens,
            .focus_query = config.focus_query,
            .output_format = config.output_format,
            .tokenizer_encoding = config.tokenizer_encoding,
            .max_tier = config.max_tier,
        };
    }

    /// Discovery settings and secret policy remain fixed for this session.
    pub fn apply(self: Settings, base: cc.Config) !cc.Config {
        if (self.budget_tokens == 0 or self.budget_tokens > 1_000_000) return error.InvalidTokenBudget;
        if (self.focus_query.len > 8192) return error.FocusQueryTooLong;
        var config = base;
        config.budget_tokens = self.budget_tokens;
        config.focus_query = self.focus_query;
        config.output_format = self.output_format;
        config.tokenizer_encoding = self.tokenizer_encoding;
        config.max_tier = self.max_tier;
        try config.validate();

        return config;
    }
};

pub fn snapshot(storage: std.mem.Allocator, analysis: *const cc.Analysis, artifact: *const cc.Artifact, config: cc.Config) ![]u8 {
    const File = struct {
        id: usize,
        path: []const u8,
        language: ?[]const u8,
        tier: cc.context.tiers.Level,
        score: f64,
        source_bytes: usize,
        protected: bool,
    };
    const files = try storage.alloc(File, analysis.files.len);
    var next: usize = 0;

    for (analysis.files, files, 0..) |file, *out, id| {
        const first = next;
        var path_protected = false;

        while (next < artifact.findings.len and artifact.findings[next].file == id) : (next += 1) {
            path_protected = path_protected or artifact.findings[next].location == .path;
        }

        out.* = .{
            .id = id,
            .path = if (path_protected) "[protected path]" else file.path,
            .language = if (file.language) |language| @tagName(language) else null,
            .tier = artifact.selection[id],
            .score = artifact.scores[id],
            .source_bytes = if (file.source) |source| source.len else 0,
            .protected = next != first,
        };
    }

    return std.json.Stringify.valueAlloc(storage, .{
        .settings = Settings.from(config),
        .secret_mode = config.secrets.mode,
        .tokens = artifact.tokens,
        .listing_count = artifact.listing_count,
        .project_count = analysis.projects.projects.len,
        .edge_count = analysis.graph.edges.len,
        .protected_count = artifact.findings.len,
        .files = files,
        .content = artifact.content,
    }, .{});
}
