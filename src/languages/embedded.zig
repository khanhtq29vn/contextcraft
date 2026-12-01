//! Static injection dispatch. Language handlers own syntax-specific decisions.

const ts = @import("tree_sitter");
const Id = @import("registry.zig").Id;
const Span = @import("../analysis/Outline.zig").Span;

pub const Segment = struct { language: Id, span: Span };

pub fn dependencies(id: Id) []const Id {
    return switch (id) {
        .markdown, .markdown_inline => &@import("markdown/embedded.zig").dependencies,
        .html, .vue, .svelte, .astro => &@import("html/embedded.zig").dependencies,
        else => &.{},
    };
}

pub fn prepareSource(parser: anytype, id: Id, source: []const u8) !void {
    if (id == .markdown) try @import("markdown/embedded.zig").prepare(parser, source);
}

pub fn segment(id: Id, current: ts.TSNode, name: []const u8, source: []const u8) ?Segment {
    return switch (id) {
        .astro => @import("astro/embedded.zig").segment(current, name, source),
        .html => @import("html/embedded.zig").segment(current, name, source),
        .vue => @import("vue/embedded.zig").segment(current, name, source),
        .svelte => @import("svelte/embedded.zig").segment(current, name, source),
        .markdown, .markdown_inline => @import("markdown/embedded.zig").segment(current, name, source),
        else => null,
    };
}
