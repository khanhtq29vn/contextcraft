//! Compile bundled Tree-sitter parsers directly from pinned dependency packages.

const std = @import("std");

const Grammar = struct {
    name: []const u8,
    dependency: ?[]const u8 = null,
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
    .{ .name = "tsx", .dependency = "grammar_typescript", .directory = "tsx", .scanner = true },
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
    .{ .name = "dart", .directory = "tree-sitter-dart-cc75f92b34037bcdbc05b12b0db7fe20677306c1", .scanner = true },
    .{ .name = "powershell", .directory = "tree-sitter-powershell-65ea6919e816a7ac142acec7ee72757f89db8439", .scanner = true },
    .{ .name = "astro", .directory = "tree-sitter-astro-213f6e6973d9b456c6e50e86f19f66877e7ef0ee", .scanner = true },
    .{ .name = "nix", .directory = "tree-sitter-nix-1633dacf24b23a966b5d136120360cf0c74bf895", .scanner = true },
    .{ .name = "markdown_inline", .dependency = "grammar_markdown", .directory = "tree-sitter-markdown-inline", .scanner = true },
};

pub fn link(b: *std.Build, contextcraft: *std.Build.Module, target: std.Build.ResolvedTarget, optimize: std.builtin.Optimize) void {
    for (grammars) |grammar| {
        const dependency = b.dependency(grammar.dependency orelse b.fmt("grammar_{s}", .{grammar.name}), .{});
        const source = dependency.path(grammar.directory);
        const module = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true, .pic = true });
        module.addIncludePath(source.path(b, "src"));
        module.addIncludePath(dependency.path(""));
        module.addCSourceFile(.{ .file = source.path(b, "src/parser.c"), .flags = grammar.c_flags });

        if (grammar.scanner) {
            module.addCSourceFile(.{ .file = source.path(b, "src/scanner.c"), .flags = grammar.c_flags });
        }

        const library = b.addLibrary(.{ .name = b.fmt("tree_sitter_{s}", .{grammar.name}), .linkage = .static, .root_module = module });
        contextcraft.linkLibrary(library);
    }
}
