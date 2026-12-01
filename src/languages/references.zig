//! Typed extraction dispatch. Data-only languages emit references only for known
//! import forms. Arbitrary strings, executable expressions, and commands are not evaluated.

const ts = @import("tree_sitter");
const std = @import("std");
const Context = @import("../analysis/ReferenceContext.zig");
const Outline = @import("../analysis/Outline.zig");
const Span = Outline.Span;

pub const Candidate = struct {
    node: ts.TSNode,
    span: Span,

    fn lessThan(_: void, a: Candidate, b: Candidate) bool {
        if (a.span.start != b.span.start) return a.span.start < b.span.start;
        if (a.span.end != b.span.end) return a.span.end > b.span.end;
        if (ts.ts_node_eq(a.node, b.node)) return false;

        // Wrapper nodes can cover exactly the same bytes as their children.
        // Preserve parent-before-child order without storing a depth per capture.
        var parent = ts.ts_node_parent(b.node);

        while (!ts.ts_node_is_null(parent)) : (parent = ts.ts_node_parent(parent)) {
            if (ts.ts_node_eq(a.node, parent)) return true;
            if (ts.ts_node_start_byte(parent) < a.span.start or ts.ts_node_end_byte(parent) > a.span.end) break;
        }

        return false;
    }
};

/// Query match order can differ from tree order. Restore preorder before
/// extracting references and outline supplements. Process each captured node once.
pub fn collectCaptured(c: *Context, candidates: []Candidate, outline: *Outline.Builder) error{OutOfMemory}!void {
    std.mem.sort(Candidate, candidates, {}, Candidate.lessThan);
    var previous: ?ts.TSNode = null;

    for (candidates) |candidate| {
        if (previous) |node| if (ts.ts_node_eq(node, candidate.node)) continue;
        try collect(c, candidate.node);
        try @import("outline.zig").collect(c.language, candidate.node, c.source, c.scratch, outline);
        previous = candidate.node;
    }
}

pub fn collect(c: *Context, current: ts.TSNode) error{OutOfMemory}!void {
    if (!ts.ts_node_is_named(current) or ts.ts_node_is_missing(current) or ts.ts_node_is_error(current)) return;

    switch (c.language) {
        .zig => try @import("zig/references.zig").collect(c, current),
        .c => try @import("c/references.zig").collect(c, current),
        .cpp => try @import("cpp/references.zig").collect(c, current),
        .rust => try @import("rust/references.zig").collect(c, current),
        .swift => try @import("swift/references.zig").collect(c, current),
        .dockerfile => try @import("dockerfile/references.zig").collect(c, current),
        .javascript, .typescript, .tsx => try @import("javascript/references.zig").collect(c, current),
        .python => try @import("python/references.zig").collect(c, current),
        .go => try @import("go/references.zig").collect(c, current),
        .java => try @import("java/references.zig").collect(c, current),
        .kotlin => try @import("kotlin/references.zig").collect(c, current),
        .scala => try @import("scala/references.zig").collect(c, current),
        .csharp => try @import("csharp/references.zig").collect(c, current),
        .elixir => try @import("elixir/references.zig").collect(c, current),
        .php => try @import("php/references.zig").collect(c, current),
        .ruby => try @import("ruby/references.zig").collect(c, current),
        .lua => try @import("lua/references.zig").collect(c, current),
        .r => try @import("r/references.zig").collect(c, current),
        .dart => try @import("dart/references.zig").collect(c, current),
        .powershell => try @import("powershell/references.zig").collect(c, current),
        .nix => try @import("nix/references.zig").collect(c, current),
        .html, .vue, .svelte, .astro => try @import("html/references.zig").collect(c, current),
        .css => try @import("css/references.zig").collect(c, current),
        .scss => try @import("scss/references.zig").collect(c, current),
        .markdown, .markdown_inline => try @import("markdown/references.zig").collect(c, current),
        .rst => try @import("rst/references.zig").collect(c, current),
        .graphql => try @import("graphql/references.zig").collect(c, current),
        .protobuf => try @import("protobuf/references.zig").collect(c, current),
        .json => try @import("json/references.zig").collect(c, current),
        .yaml => try @import("yaml/references.zig").collect(c, current),
        .bash => try @import("bash/references.zig").collect(c, current),
        .cmake => try @import("cmake/references.zig").collect(c, current),
        .make => try @import("make/references.zig").collect(c, current),
        .just => try @import("just/references.zig").collect(c, current),
        .hcl => try @import("hcl/references.zig").collect(c, current),
        .sql => try @import("sql/references.zig").collect(c, current),
        else => {},
    }
}
