//! Stable status codes and metadata-only diagnostics. Error names contain no source.

const std = @import("std");
const cc = @import("contextcraft");

pub const Status = enum(c_int) {
    ok = 0,
    invalid_argument = 1,
    out_of_memory = 2,
    io = 3,
    secrets_detected = 4,
    runtime = 5,
};

pub const Error = extern struct {
    code: c_int = 0,
    name: ?[*:0]const u8 = null,
    file: usize = std.math.maxInt(usize),
    stage: ?[*:0]const u8 = null,
    line: usize = 0,
    column: usize = 0,
};

pub fn clear(output: ?*Error) void {
    if (output) |value| value.* = .{};
}

pub fn fail(output: ?*Error, err: anyerror, diagnostic: ?cc.Diagnostic) c_int {
    const status: Status = switch (err) {
        error.OutOfMemory => .out_of_memory,
        error.SecretsDetected => .secrets_detected,
        error.FileNotFound,
        error.AccessDenied,
        error.NotDir,
        error.IsDir,
        error.PermissionDenied,
        error.NameTooLong,
        error.SymLinkLoop,
        error.InputOutput,
        error.SystemResources,
        => .io,
        error.InvalidArgument,
        error.InvalidPath,
        error.DuplicatePath,
        error.InvalidConfiguration,
        error.InvalidTokenBudget,
        error.InvalidFileSizeLimit,
        error.InvalidWorkerCount,
        error.InvalidManifest,
        error.InvalidCompilationDatabase,
        error.BudgetTooSmall,
        error.InputTooLarge,
        error.InvalidUtf8,
        error.InvalidXmlCharacter,
        error.InvalidSecretAllowPattern,
        => .invalid_argument,
        else => .runtime,
    };

    if (output) |value| {
        value.* = .{ .code = @backingInt(status), .name = @errorName(err).ptr };

        if (diagnostic) |detail| {
            value.file = detail.file;
            value.stage = switch (detail.stage) {
                .input => "input",
                .syntax => "syntax",
                .manifest => "manifest",
                .compilation_database => "compilation_database",
            };
            if (detail.position) |position| {
                value.line = position.line;
                value.column = position.column;
            }
        }
    }

    return @backingInt(status);
}
