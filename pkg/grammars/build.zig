//! Build the bundled Tree-sitter parsers with separate include paths.

const std = @import("std");

const Grammar = struct {
    name: []const u8,
    package: ?[]const u8 = null,
    directory: []const u8 = "",
    scanner: bool = false,
    c_flags: []const []const u8 = &.{"-std=c11"},
};

const grammars: []const Grammar = &.{
    .{ .name = "zig" },
    .{ .name = "c" },
    .{ .name = "cpp", .scanner = true },
    .{ .name = "rust", .scanner = true },
    .{ .name = "swift", .scanner = true },
    .{ .name = "go" },
    .{ .name = "html", .scanner = true },
    .{ .name = "json" },
    .{ .name = "javascript", .scanner = true },
    .{ .name = "markdown", .directory = "tree-sitter-markdown", .scanner = true },
    .{ .name = "python", .scanner = true },
    .{ .name = "elixir", .scanner = true },
    .{ .name = "kotlin", .scanner = true },
    .{ .name = "vue", .scanner = true },
    .{ .name = "svelte", .scanner = true },
    .{ .name = "typescript", .directory = "typescript", .scanner = true },
    .{ .name = "tsx", .package = "typescript", .directory = "tsx", .scanner = true },
    .{ .name = "toml", .scanner = true },
    .{ .name = "yaml", .scanner = true },
    .{ .name = "bash", .scanner = true },
    .{ .name = "csharp", .scanner = true },
    .{ .name = "lua", .scanner = true },
    .{ .name = "ruby", .scanner = true },
    .{ .name = "scala", .scanner = true },
    .{ .name = "graphql" },
    .{ .name = "hcl", .scanner = true },
    .{ .name = "dockerfile", .scanner = true },
    .{ .name = "make" },
    .{ .name = "just", .scanner = true, .c_flags = &.{ "-std=c11", "-UNDEBUG" } },
    .{ .name = "rst", .scanner = true },
    .{ .name = "css", .scanner = true },
    .{ .name = "scss", .scanner = true },
    .{ .name = "protobuf" },
    .{ .name = "cmake", .scanner = true },
    .{ .name = "sql", .scanner = true },
    .{ .name = "java" },
    .{ .name = "php", .directory = "php", .scanner = true },
    .{ .name = "r", .scanner = true },
    .{ .name = "dart", .scanner = true },
    .{ .name = "powershell", .scanner = true },
    .{ .name = "astro", .scanner = true },
    .{ .name = "nix", .scanner = true },
    .{ .name = "markdown_inline", .package = "markdown", .directory = "tree-sitter-markdown-inline", .scanner = true },
};

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const bundle = b.addModule("grammars", .{
        .root_source_file = b.path("root.zig"),
        .target = target,
        .optimize = optimize,
    });

    for (grammars) |grammar| {
        const package = b.path(b.fmt("sources/{s}", .{grammar.package orelse grammar.name}));
        const source = package.path(b, grammar.directory);
        const src = source.path(b, "src");
        const module = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true, .pic = true });
        module.addIncludePath(src);
        module.addIncludePath(package);
        module.addCSourceFile(.{ .file = src.path(b, "parser.c"), .flags = grammar.c_flags });

        if (grammar.scanner) {
            module.addCSourceFile(.{ .file = src.path(b, "scanner.c"), .flags = grammar.c_flags });
        }

        const library = b.addLibrary(.{ .name = b.fmt("tree_sitter_{s}", .{grammar.name}), .linkage = .static, .root_module = module });
        bundle.linkLibrary(library);
    }
}
