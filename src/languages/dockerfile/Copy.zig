//! Copy operands borrow source or analysis storage, never parser scratch.
name: []const u8,
span: @import("../../analysis/Outline.zig").Span,
excludes: []const []const u8 = &.{},
