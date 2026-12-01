//! Fence labels and inline syntax are Markdown-specific injection rules.

const std = @import("std");
const ts = @import("tree_sitter");
const Id = @import("../registry.zig").Id;
const Segment = @import("../embedded.zig").Segment;
const node = @import("../../syntax/node.zig");

pub const dependencies = [_]Id{ .markdown_inline, .html, .css, .javascript, .typescript, .tsx, .json, .scss };

pub fn segment(current: ts.TSNode, name: []const u8, source: []const u8) ?Segment {
    const range = node.span(current);
    if (std.mem.eql(u8, name, "embedded.html")) return .{ .language = .html, .span = range };
    if (std.mem.eql(u8, name, "embedded.inline")) return .{ .language = .markdown_inline, .span = range };
    if (!std.mem.eql(u8, name, "embedded.code")) return null;
    const parent = ts.ts_node_parent(current);
    const info = @import("../../syntax/literals.zig").child(parent, "info_string") orelse return null;

    var words = std.mem.tokenizeAny(u8, node.text(info, source), " \t\r\n");
    const label = words.next() orelse return null;

    return .{ .language = fence(label) orelse return null, .span = range };
}

pub fn fence(label: []const u8) ?Id {
    const Alias = struct { name: []const u8, id: Id };
    const aliases = [_]Alias{
        .{ .name = "ps1", .id = .powershell }, .{ .name = "pwsh", .id = .powershell },
        .{ .name = "js", .id = .javascript },  .{ .name = "jsx", .id = .javascript },
        .{ .name = "ts", .id = .typescript },  .{ .name = "py", .id = .python },
        .{ .name = "sh", .id = .bash },        .{ .name = "shell", .id = .bash },
        .{ .name = "cs", .id = .csharp },      .{ .name = "c++", .id = .cpp },
        .{ .name = "md", .id = .markdown },    .{ .name = "yml", .id = .yaml },
        .{ .name = "proto", .id = .protobuf }, .{ .name = "tf", .id = .hcl },
        .{ .name = "rb", .id = .ruby },        .{ .name = "ex", .id = .elixir },
    };

    for (aliases) |alias| if (std.ascii.eqlIgnoreCase(alias.name, label)) return alias.id;

    for (@import("../registry.zig").descriptors) |descriptor| if (std.ascii.eqlIgnoreCase(@tagName(descriptor.id), label)) return descriptor.id;

    return null;
}

/// Scan labels before worker queries are shared. This conservatively includes
/// nested fences and leaves query allocation to the parser owner.
pub fn prepare(parser: anytype, source: []const u8) !void {
    var lines = std.mem.splitScalar(u8, source, '\n');

    while (lines.next()) |line| {
        const trimmed = std.mem.trimStart(u8, line, " \t>");
        if (!std.mem.startsWith(u8, trimmed, "```") and !std.mem.startsWith(u8, trimmed, "~~~")) continue;
        var start: usize = 0;

        while (start < trimmed.len and trimmed[start] == trimmed[0]) start += 1;
        var words = std.mem.tokenizeAny(u8, trimmed[start..], " \t\r");
        if (words.next()) |label| if (fence(label)) |id| try parser.prepare(id);
    }
}
