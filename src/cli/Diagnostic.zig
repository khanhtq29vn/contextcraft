//! Argument diagnostics borrow argv and static option metadata until reporting.

const std = @import("std");
const Diagnostic = @This();

kind: enum { unknown_option, missing_value, unexpected_value, invalid_value, conflict, requires_playground, empty_path, invalid_input, mixed_inputs, input_failure, output_failure, output_is_input } = .unknown_option,
option: []const u8 = "",
value: []const u8 = "",
expected: []const u8 = "",

pub fn report(self: Diagnostic) void {
    switch (self.kind) {
        .unknown_option => std.debug.print("contextcraft: error: unknown option '{s}'\n", .{self.option}),
        .missing_value => std.debug.print("contextcraft: error: {s} needs a value\n  expected {s}\n", .{ self.option, self.expected }),
        .unexpected_value => std.debug.print("contextcraft: error: {s} does not take a value\n", .{self.option}),
        .invalid_value => std.debug.print("contextcraft: error: invalid value '{s}' for {s}\n  expected {s}\n", .{ self.value, self.option, self.expected }),
        .conflict => std.debug.print("contextcraft: error: cannot combine {s} with {s}\n", .{ self.option, self.value }),
        .requires_playground => std.debug.print("contextcraft: error: {s} requires --playground\n", .{self.option}),
        .empty_path => std.debug.print("contextcraft: error: input paths must not be empty\n", .{}),
        .mixed_inputs => std.debug.print("contextcraft: error: directory '{s}' cannot be combined with other inputs\n  choose one directory or multiple files\n", .{self.option}),
        .invalid_input, .input_failure => std.debug.print("contextcraft: error: input '{s}': {s}\n", .{ self.option, self.expected }),
        .output_failure => std.debug.print("contextcraft: error: output '{s}': {s}\n", .{ self.option, self.expected }),
        .output_is_input => std.debug.print("contextcraft: error: output '{s}' is also an explicit input\n  choose another --output path\n", .{self.option}),
    }

    if (self.kind != .input_failure and self.kind != .output_failure) std.debug.print("Try 'contextcraft --help' for usage.\n", .{});
}

pub fn describe(err: anyerror) []const u8 {
    return switch (err) {
        error.FileNotFound => "file or directory not found",
        error.AccessDenied => "permission denied",
        error.IsDir => "expected a file, found a directory",
        error.NotDir => "expected a directory",
        error.NotRegularFile => "expected a regular file",
        error.OutOfMemory => "not enough memory to complete the operation",
        error.InvalidTokenBudget => "budget_tokens must be a positive integer",
        error.InvalidFileSizeLimit => "max_file_size_bytes must be below 4 GiB",
        error.InvalidWorkerCount => "analysis_workers must be between 0 and 8",
        error.InvalidExcludePattern => "exclusion patterns must be non-empty and contain no leading ! or newline",
        error.InvalidSecretAllowPattern => "secret allow patterns must be valid repository-relative patterns",
        error.InvalidEnumTag => "unrecognized configuration value",
        error.UnknownField => "unknown configuration field",
        error.DuplicateField => "duplicate configuration field",
        error.UnexpectedToken => "unexpected JSON value or type",
        error.InvalidNumber, error.Overflow => "configuration number is invalid or out of range",
        error.SyntaxError, error.UnexpectedEndOfInput => "invalid JSON",
        error.BudgetTooSmall => "the token budget cannot fit the output framing. Increase --budget",
        error.SecretsDetected => "potential secrets detected. Use --secrets redact to generate protected output",
        error.InvalidPath => "invalid repository-relative path",
        error.InvalidIncludeDirectory => "include directories must be valid repository-relative paths",
        error.InvalidUtf8 => "input contains invalid UTF-8",
        error.AddressInUse => "playground port is already in use. Choose another --port or use --port 0",
        else => @errorName(err),
    };
}
