//! Repository-local declarations, owned by Analysis or borrowed from its source.

const Span = @import("Outline.zig").Span;

const Definition = @This();
pub const Kind = enum { namespace, symbol, fragment, relation, target, recipe };
kind: Kind,
name: []const u8,
span: Span,
