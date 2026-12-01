//! Static outline policy dispatch. Parsers own only native resources and spans.

const std = @import("std");
const ts = @import("tree_sitter");
const Id = @import("registry.zig").Id;
const Builder = @import("../analysis/Outline.zig").Builder;

pub fn allows(id: Id, first: ts.TSNode, last: ts.TSNode, inclusive: bool, source: []const u8) bool {
    return switch (id) {
        .c, .cpp => @import("c/outline.zig").allows(first, last, inclusive, source),
        .rust => @import("rust/outline.zig").allows(first, last, inclusive, source),
        .swift => @import("swift/outline.zig").allows(first, last, inclusive, source),
        else => true,
    };
}

pub fn collect(id: Id, current: ts.TSNode, source: []const u8, scratch: std.mem.Allocator, outline: *Builder) !void {
    switch (id) {
        .zig => try @import("zig/outline.zig").collect(current, source, scratch, outline),
        .sql => try @import("sql/outline.zig").collect(current, source, scratch, outline),
        else => {},
    }
}
