//! Central output protection. Raw Analysis remains available to library callers.
//! Every high-level context generator enforces its configured secret policy.

pub const Policy = @import("secrets/Policy.zig");
pub const Finding = @import("secrets/Finding.zig");
pub const Detector = @import("secrets/Detector.zig");
pub const rules = @import("secrets/rules.zig");
pub const redact = @import("secrets/redact.zig");

const regex = @import("regex");

pub const Error = regex.RegexError || regex.program.BuildError || regex.program.MatchError || error{
    BufferTooSmall,
    InvalidSecretAllowPattern,
    InvalidSecretSpan,
    InvalidSecretRule,
    TooManySecretFindings,
    SecretsDetected,
    SecretDetectorRequired,
};
