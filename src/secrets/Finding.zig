//! Metadata only. Never retain, hash, log, or serialize the matched value here.

const Span = @import("../analysis/Outline.zig").Span;

pub const Rule = enum {
    sensitive_file,
    private_key,
    aws_access_key,
    github_token,
    google_api_key,
    openai_key,
    slack_token,
    stripe_key,
    discord_token,
    telegram_token,
    jwt,
    credential_assignment,
    url_credentials,
    bearer_token,
};

pub const Location = enum { source, path };

file: usize,
location: Location = .source,
span: Span,
rule: Rule,
