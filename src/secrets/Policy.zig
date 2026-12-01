//! Output protection applies equally to CLI and library generation.

const std = @import("std");
const zlob = @import("zlob");

const Policy = @This();
pub const Mode = enum { redact, block, off };

mode: Mode = .redact,

/// Explicit exemptions bypass both path protection and content detection.
/// Patterns match repository-relative paths. Keep exceptions narrowly scoped.
allow_paths: []const []const u8 = &.{},

pub fn validate(self: Policy) !void {
    for (self.allow_paths) |pattern| {
        if (pattern.len == 0 or std.mem.indexOfAny(u8, pattern, "\x00\r\n") != null) return error.InvalidSecretAllowPattern;
    }
}

pub fn allows(self: Policy, path: []const u8) bool {
    for (self.allow_paths) |pattern| {
        if (zlob.fnmatch.fnmatch(pattern, path, .{ .doublestar_recursive = true })) return true;
    }

    return false;
}

pub fn sensitivePath(path: []const u8) bool {
    const name = std.fs.path.basename(path);
    if (std.ascii.eqlIgnoreCase(name, ".env") or std.ascii.startsWithIgnoreCase(name, ".env.")) return true;

    for ([_][]const u8{ ".pem", ".key", ".p12", ".pfx", ".jks", ".keystore" }) |extension| {
        if (std.ascii.endsWithIgnoreCase(name, extension)) return true;
    }

    for ([_][]const u8{ "credentials", "credentials.json", "service-account.json", ".netrc", "_netrc", ".npmrc", ".pypirc", "id_rsa", "id_dsa", "id_ecdsa", "id_ed25519" }) |candidate| {
        if (std.ascii.eqlIgnoreCase(name, candidate)) return true;
    }

    return false;
}
