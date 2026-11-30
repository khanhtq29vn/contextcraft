//! Error context contains values only, so it survives failed arena construction.

const Diagnostic = @This();
pub const Stage = enum { input, syntax, manifest, compilation_database };
pub const Position = struct { line: usize, column: usize };

file: usize,
stage: Stage,

/// One-based source location when a parser can provide it.
position: ?Position = null,

pub fn set(output: ?*?Diagnostic, file: usize, stage: Stage) void {
    if (output) |value| value.* = .{ .file = file, .stage = stage };
}
