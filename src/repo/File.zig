//! Repository file data, independent of filesystem traversal and project providers.

const languages = @import("../languages/registry.zig");
const Outline = @import("../analysis/Outline.zig");
const Reference = @import("../analysis/references.zig").Reference;

pub const Id = usize;

/// Borrowed only during Analysis.init. Paths use repository-relative
/// forward slashes. Null source keeps binary/path-only dependency targets indexed.
pub const Input = struct {
    path: []const u8,
    source: ?[]const u8 = null,
    language: ?languages.Id = null,
};

/// All slices belong to the containing Analysis.
path: []const u8,
source: ?[]const u8,
language: ?languages.Id,
outline: Outline = .{},
references: []const Reference = &.{},

definitions: []const @import("../analysis/Definition.zig") = &.{},
