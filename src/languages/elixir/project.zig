//! Static local project metadata. Build tools are never executed.

const std = @import("std");
const r = @import("../../project/metadata.zig");
const Context = @import("../../project/DiscoveryContext.zig");
const syntax = @import("../../manifest/literals.zig");

pub const supported_languages: []const @import("../registry.zig").Id = &.{.elixir};

pub fn read(context: *Context, source: []const u8, _: []const u8) !bool {
    const storage = context.storage;
    const scratch = context.scratch;
    var project = context.project;
    const root = project.root;
    const roots = &context.roots;
    const dependencies = &context.dependencies;
    const defaults: []const []const u8 = &.{"lib"};
    try roots.appendSlice(scratch, try r.roots(storage, root, defaults));
    const tokens = syntax.lex(scratch, source) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => &.{},
    };

    for (tokens, 0..) |token, i| {
        if (i + 2 >= tokens.len) continue;
        if ((token.is("app") or token.is("package")) and (tokens[i + 1].is(":") or tokens[i + 1].is("="))) {
            if (syntax.literal(tokens[i + 2 .. i + 3])) |value| project.name = try r.copy(storage, value) else if (tokens[i + 2].is(":") and i + 3 < tokens.len) project.name = tokens[i + 3].text;
        }

        if (token.is("path") and (tokens[i + 1].is(":") or tokens[i + 1].is("="))) {
            if (syntax.literal(tokens[i + 2 .. i + 3])) |value| try dependencies.append(storage, .{ .alias = std.fs.path.basename(value), .root = try joined(storage, root, value) });
        }

        if (token.is("apps_path") and tokens[i + 1].is(":")) {
            if (syntax.literal(tokens[i + 2 .. i + 3])) |value| project.workspace_patterns = try storage.dupe([]const u8, &.{try std.fmt.allocPrint(storage, "{s}/*", .{value})});
        }

        if (token.is("elixirc_paths") and tokens[i + 1].is(":")) {
            const end = syntax.matching(tokens, i + 2) orelse continue;
            const values = try syntax.strings(scratch, tokens[i + 2 .. end + 1]);
            try roots.appendSlice(scratch, try r.roots(storage, root, values));
        }
    }

    context.project = project;

    return true;
}

fn joined(storage: std.mem.Allocator, root: []const u8, value: []const u8) ![]const u8 {
    return try r.path.rootPath(storage, root, value) orelse error.InvalidManifest;
}

pub fn matches(name: []const u8) bool {
    return std.mem.eql(u8, name, "mix.exs");
}
