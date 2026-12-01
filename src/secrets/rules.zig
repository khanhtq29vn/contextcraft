//! Deliberately regular patterns: no backreferences or lookaround. Prefix checks
//! skip unrelated rules before invoking the bounded, allocation-free matcher.

const Rule = @import("Finding.zig").Rule;

pub const Definition = struct {
    id: Rule,
    pattern: []const u8,
    keywords: []const []const u8,
    case_insensitive: bool = false,
};

pub const definitions = [_]Definition{
    .{ .id = .private_key, .pattern = "-----BEGIN (?:[A-Z0-9]+ )?PRIVATE KEY(?: BLOCK)?-----", .keywords = &.{"-----BEGIN "} },
    .{ .id = .aws_access_key, .pattern = "\\b(?:AKIA|ASIA)[A-Z0-9]{16}\\b", .keywords = &.{ "AKIA", "ASIA" } },
    .{ .id = .github_token, .pattern = "\\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})\\b", .keywords = &.{ "ghp_", "gho_", "ghu_", "ghs_", "ghr_", "github_pat_" } },
    .{ .id = .google_api_key, .pattern = "\\bAIza[A-Za-z0-9_-]{35}\\b", .keywords = &.{"AIza"} },
    .{ .id = .openai_key, .pattern = "\\bsk-(?:proj-|svcacct-)?[A-Za-z0-9_-]{20,}", .keywords = &.{"sk-"} },
    .{ .id = .slack_token, .pattern = "\\bxox[baprs]-[A-Za-z0-9-]{10,}", .keywords = &.{ "xoxb-", "xoxa-", "xoxp-", "xoxr-", "xoxs-" } },
    .{ .id = .stripe_key, .pattern = "\\b[rs]k_(?:live|test)_[A-Za-z0-9]{16,}", .keywords = &.{ "sk_live_", "sk_test_", "rk_live_", "rk_test_" } },
    .{ .id = .discord_token, .pattern = "\\b(?:mfa\\.[A-Za-z0-9_-]{40,}|[MN][A-Za-z0-9_-]{23,27}\\.[A-Za-z0-9_-]{6}\\.[A-Za-z0-9_-]{25,})", .keywords = &.{ ".", "mfa." } },
    .{ .id = .telegram_token, .pattern = "\\b[0-9]{8,12}:[A-Za-z0-9_-]{35}\\b", .keywords = &.{":"} },
    .{ .id = .jwt, .pattern = "\\beyJ[A-Za-z0-9_-]{8,}\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+", .keywords = &.{"eyJ"} },
    .{
        .id = .credential_assignment,
        .pattern =
        \\\b(?:[A-Za-z0-9]+[_-])?(?:aws[_-]?secret[_-]?access[_-]?key|api[_-]?key|api[_-]?token|access[_-]?token|auth[_-]?token|refresh[_-]?token|session[_-]?token|client[_-]?secret|secret[_-]?key|accountkey|password|passwd|pwd|token|secret)["']?[ \t]*(?::[ \t]*\??\[\]const[ \t]+u8[ \t]*)?[:=][ \t]*["'`A-Za-z0-9_./+~$!@%=-]
        ,
        .keywords = &.{ "key", "token", "secret", "password", "passwd", "pwd" },
        .case_insensitive = true,
    },
    .{ .id = .bearer_token, .pattern = "\\bBearer[ \\t]+[A-Za-z0-9._~+/-]{16,}={0,2}", .keywords = &.{"bearer"}, .case_insensitive = true },
    .{ .id = .url_credentials, .pattern = "(?:https?|postgres(?:ql)?|mysql|mongodb(?:\\+srv)?|redis|amqps?|ftp)://[^ \\t\\r\\n/:@]+:[^ \\t\\r\\n/@]+@", .keywords = &.{"://"}, .case_insensitive = true },
};
