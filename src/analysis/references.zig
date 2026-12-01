//! References own normalized names or borrow source text. Native trees never escape.

const Span = @import("Outline.zig").Span;

pub const FileReference = struct {
    path: []const u8,
    span: Span,
};

pub const NamedReference = struct {
    name: []const u8,
    span: Span,
};

pub const RustUse = struct { name: []const u8, span: Span, context: []const []const u8, test_only: bool = false };
pub const RustModule = struct {
    name: []const u8,
    span: Span,
    context: []const []const u8,
    inline_body: bool,
    path_override: ?[]const u8 = null,
    unsupported_path: bool = false,
    test_only: bool = false,
};

/// The resolver uses the syntax family even when this reference came from an
/// embedded script, style, template expression, or fenced code example.
pub const ImportKind = enum { cpp, javascript, python, go, jvm, dotnet, elixir, php, ruby, lua, r, asset, css, scss, graphql, protobuf, hcl, bash, cmake, make, just, sql, json, yaml, markdown, rst, dart, powershell, nix };
pub const Binding = struct { local: []const u8, imported: []const u8 };
pub const ModuleImport = struct {
    kind: ImportKind,
    name: []const u8,
    span: Span,
    mode: enum { module, file, namespace, symbol, glob, target } = .module,
    alias: ?[]const u8 = null,
    members: []const []const u8 = &.{},
    bindings: []const Binding = &.{},
    commonjs: bool = false,
    typed: bool = false,
    include_hidden: bool = false,
    /// Lexical namespace for relative qualified names.
    scope: []const u8 = "",
    /// Resolve a path from the scanned repository instead of its importer or project.
    repository_relative: bool = false,
    /// C# using directives can apply to every visible file in their project.
    global: bool = false,
    /// Type usages consult lexical and global usings after direct name lookup.
    usage: bool = false,
};

pub const Reference = union(enum) {
    module: ModuleImport,
    relative_file: FileReference,
    c_include: FileReference,
    c_system_include: FileReference,
    zig_module: NamedReference,
    rust_use: RustUse,
    rust_module: RustModule,
    swift_module: NamedReference,
    docker_copy: @import("../languages/dockerfile/Copy.zig"),

    /// The syntax is recognized but cannot be reduced to a literal reference.
    dynamic: Span,

    pub fn shifted(self: Reference, offset: usize) Reference {
        var result = self;

        switch (result) {
            .dynamic => |*span| {
                span.start += offset;
                span.end += offset;
            },
            inline else => |*value| {
                value.span.start += offset;
                value.span.end += offset;
            },
        }

        return result;
    }
};
