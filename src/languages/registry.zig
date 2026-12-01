//! Static language metadata. Grammar packages are pinned in build.zig.zon.
//! Grammar source paths and compiler settings are in src/build/grammars.zig.

const std = @import("std");
const ts = @import("tree_sitter");

pub const Id = enum { zig, c, cpp, rust, swift, go, html, json, javascript, markdown, python, elixir, kotlin, vue, svelte, typescript, tsx, toml, yaml, bash, csharp, lua, ruby, scala, graphql, hcl, dockerfile, make, just, rst, css, scss, protobuf, cmake, sql, java, php, r, markdown_inline, dart, powershell, astro, nix };

pub const Descriptor = struct {
    id: Id,
    extensions: []const []const u8,
    filenames: []const []const u8 = &.{},
    query: []const u8,
    ignore_patterns: []const u8 = "",
    directory_peers: bool = false,
    documentation: enum { all, comment_style } = .all,

    pub fn grammar(self: Descriptor) ?*const ts.TSLanguage {
        return switch (self.id) {
            .zig => tree_sitter_zig(),
            .c => tree_sitter_c(),
            .cpp => tree_sitter_cpp(),
            .rust => tree_sitter_rust(),
            .swift => tree_sitter_swift(),
            .go => tree_sitter_go(),
            .html => tree_sitter_html(),
            .json => tree_sitter_json(),
            .javascript => tree_sitter_javascript(),
            .markdown => tree_sitter_markdown(),
            .python => tree_sitter_python(),
            .elixir => tree_sitter_elixir(),
            .kotlin => tree_sitter_kotlin(),
            .vue => tree_sitter_vue(),
            .svelte => tree_sitter_svelte(),
            .typescript => tree_sitter_typescript(),
            .tsx => tree_sitter_tsx(),
            .toml => tree_sitter_toml(),
            .yaml => tree_sitter_yaml(),
            .bash => tree_sitter_bash(),
            .csharp => tree_sitter_c_sharp(),
            .lua => tree_sitter_lua(),
            .ruby => tree_sitter_ruby(),
            .scala => tree_sitter_scala(),
            .graphql => tree_sitter_graphql(),
            .hcl => tree_sitter_hcl(),
            .dockerfile => tree_sitter_containerfile(),
            .make => tree_sitter_make(),
            .just => tree_sitter_just(),
            .rst => tree_sitter_rst(),
            .css => tree_sitter_css(),
            .scss => tree_sitter_scss(),
            .protobuf => tree_sitter_proto(),
            .cmake => tree_sitter_cmake(),
            .sql => tree_sitter_sql(),
            .java => tree_sitter_java(),
            .php => tree_sitter_php(),
            .r => tree_sitter_r(),
            .dart => tree_sitter_dart(),
            .powershell => tree_sitter_powershell(),
            .astro => tree_sitter_astro(),
            .nix => tree_sitter_nix(),
            .markdown_inline => tree_sitter_markdown_inline(),
        };
    }
};

pub const descriptors = [_]Descriptor{
    .{ .documentation = .comment_style, .id = .zig, .ignore_patterns = @import("zig/ignore.zig").patterns, .extensions = &.{".zig"}, .filenames = &.{}, .query = @embedFile("zig/outline.scm") ++ "\n" ++ @embedFile("zig/references.scm") },
    .{ .documentation = .comment_style, .id = .c, .ignore_patterns = @import("c/ignore.zig").patterns, .extensions = &.{ ".c", ".h" }, .filenames = &.{}, .query = @embedFile("c/outline.scm") ++ "\n" ++ @embedFile("c/references.scm") },
    .{ .documentation = .comment_style, .id = .cpp, .ignore_patterns = @import("cpp/ignore.zig").patterns, .extensions = &.{ ".cpp", ".cc", ".cxx", ".c++", ".C", ".hpp", ".hh", ".hxx", ".h++", ".H", ".ipp", ".tpp", ".inl", ".cppm", ".ixx", ".mpp", ".cxxm", ".ccm" }, .filenames = &.{}, .query = @embedFile("c/outline.scm") ++ "\n" ++ @embedFile("cpp/outline.scm") ++ "\n" ++ @embedFile("cpp/references.scm") },
    .{ .documentation = .comment_style, .id = .rust, .ignore_patterns = @import("rust/ignore.zig").patterns, .extensions = &.{".rs"}, .filenames = &.{}, .query = @embedFile("rust/outline.scm") ++ "\n" ++ @embedFile("rust/references.scm") },
    .{ .documentation = .comment_style, .id = .swift, .ignore_patterns = @import("swift/ignore.zig").patterns, .extensions = &.{".swift"}, .filenames = &.{}, .query = @embedFile("swift/outline.scm") ++ "\n" ++ @embedFile("swift/references.scm") },
    .{ .directory_peers = true, .id = .go, .ignore_patterns = @import("go/ignore.zig").patterns, .extensions = &.{".go"}, .filenames = &.{}, .query = @embedFile("go/outline.scm") ++ "\n" ++ @embedFile("go/references.scm") },
    .{ .id = .html, .extensions = &.{ ".html", ".htm" }, .filenames = &.{}, .query = @embedFile("html/outline.scm") ++ "\n" ++ @embedFile("html/references.scm") },
    .{ .id = .json, .extensions = &.{".json"}, .filenames = &.{}, .query = @embedFile("json/outline.scm") ++ "\n" ++ @embedFile("json/references.scm") },
    .{ .id = .javascript, .ignore_patterns = @import("javascript/ignore.zig").patterns, .extensions = &.{ ".js", ".jsx", ".mjs", ".cjs" }, .filenames = &.{}, .query = @embedFile("javascript/outline.scm") ++ "\n" ++ @embedFile("javascript/references.scm") },
    .{ .id = .markdown, .extensions = &.{ ".md", ".markdown", ".mdown", ".mkd" }, .filenames = &.{}, .query = @embedFile("markdown/block.scm") ++ "\n" ++ @embedFile("markdown/references.scm") },
    .{ .id = .python, .ignore_patterns = @import("python/ignore.zig").patterns, .extensions = &.{ ".py", ".pyi", ".pyw" }, .filenames = &.{}, .query = @embedFile("python/outline.scm") ++ "\n" ++ @embedFile("python/references.scm") },
    .{ .id = .elixir, .ignore_patterns = @import("elixir/ignore.zig").patterns, .extensions = &.{ ".ex", ".exs" }, .filenames = &.{}, .query = @embedFile("elixir/outline.scm") ++ "\n" ++ @embedFile("elixir/references.scm") },
    .{ .id = .kotlin, .ignore_patterns = @import("kotlin/ignore.zig").patterns, .extensions = &.{ ".kt", ".kts" }, .filenames = &.{}, .query = @embedFile("kotlin/outline.scm") ++ "\n" ++ @embedFile("kotlin/references.scm") },
    .{ .id = .vue, .ignore_patterns = @import("vue/ignore.zig").patterns, .extensions = &.{".vue"}, .filenames = &.{}, .query = @embedFile("vue/outline.scm") ++ "\n" ++ @embedFile("html/references.scm") },
    .{ .id = .svelte, .ignore_patterns = @import("svelte/ignore.zig").patterns, .extensions = &.{".svelte"}, .filenames = &.{}, .query = @embedFile("svelte/outline.scm") ++ "\n" ++ @embedFile("html/references.scm") },
    .{ .id = .typescript, .ignore_patterns = @import("typescript/ignore.zig").patterns, .extensions = &.{ ".ts", ".mts", ".cts" }, .filenames = &.{}, .query = @embedFile("typescript/outline.scm") ++ "\n" ++ @embedFile("typescript/references.scm") },
    .{ .id = .tsx, .ignore_patterns = @import("typescript/ignore.zig").patterns, .extensions = &.{".tsx"}, .filenames = &.{}, .query = @embedFile("tsx/outline.scm") ++ "\n" ++ @embedFile("typescript/references.scm") },
    .{ .id = .toml, .extensions = &.{".toml"}, .filenames = &.{}, .query = @embedFile("toml/outline.scm") ++ "\n" ++ @embedFile("toml/references.scm") },
    .{ .id = .yaml, .extensions = &.{ ".yaml", ".yml" }, .filenames = &.{}, .query = @embedFile("yaml/outline.scm") ++ "\n" ++ @embedFile("yaml/references.scm") },
    .{ .id = .bash, .extensions = &.{".sh"}, .filenames = &.{ ".bashrc", ".bash_profile", ".profile" }, .query = @embedFile("bash/outline.scm") ++ "\n" ++ @embedFile("bash/references.scm") },
    .{ .id = .csharp, .extensions = &.{ ".cs", ".csx" }, .filenames = &.{}, .query = @embedFile("csharp/outline.scm") ++ "\n" ++ @embedFile("csharp/references.scm") },
    .{ .id = .lua, .ignore_patterns = @import("lua/ignore.zig").patterns, .extensions = &.{".lua"}, .filenames = &.{}, .query = @embedFile("lua/outline.scm") ++ "\n" ++ @embedFile("lua/references.scm") },
    .{ .id = .ruby, .ignore_patterns = @import("ruby/ignore.zig").patterns, .extensions = &.{".rb"}, .filenames = &.{ "Gemfile", "Rakefile", "Brewfile", "Vagrantfile" }, .query = @embedFile("ruby/outline.scm") ++ "\n" ++ @embedFile("ruby/references.scm") },
    .{ .id = .scala, .ignore_patterns = @import("scala/ignore.zig").patterns, .extensions = &.{ ".scala", ".sc" }, .filenames = &.{}, .query = @embedFile("scala/outline.scm") ++ "\n" ++ @embedFile("scala/references.scm") },
    .{ .id = .graphql, .extensions = &.{ ".graphql", ".gql", ".graphqls" }, .filenames = &.{}, .query = @embedFile("graphql/outline.scm") ++ "\n" ++ @embedFile("graphql/references.scm") },
    .{ .directory_peers = true, .id = .hcl, .ignore_patterns = @import("hcl/ignore.zig").patterns, .extensions = &.{ ".hcl", ".tf", ".tfvars" }, .filenames = &.{".terraform.lock.hcl"}, .query = @embedFile("hcl/outline.scm") ++ "\n" ++ @embedFile("hcl/references.scm") },
    .{ .id = .dockerfile, .extensions = &.{ ".dockerfile", ".containerfile" }, .filenames = &.{ "Dockerfile", "Containerfile" }, .query = @embedFile("dockerfile/outline.scm") ++ "\n" ++ @embedFile("dockerfile/references.scm") },
    .{ .id = .make, .extensions = &.{ ".mk", ".mak", ".make" }, .filenames = &.{ "Makefile", "makefile", "GNUmakefile" }, .query = @embedFile("make/outline.scm") ++ "\n" ++ @embedFile("make/references.scm") },
    .{ .id = .just, .extensions = &.{".just"}, .filenames = &.{ "justfile", ".justfile", "Justfile" }, .query = @embedFile("just/outline.scm") ++ "\n" ++ @embedFile("just/references.scm") },
    .{ .id = .rst, .extensions = &.{ ".rst", ".rest" }, .filenames = &.{}, .query = @embedFile("rst/outline.scm") ++ "\n" ++ @embedFile("rst/references.scm") },
    .{ .id = .css, .extensions = &.{".css"}, .filenames = &.{}, .query = @embedFile("css/outline.scm") ++ "\n" ++ @embedFile("css/references.scm") },
    .{ .id = .scss, .extensions = &.{".scss"}, .filenames = &.{}, .query = @embedFile("scss/outline.scm") ++ "\n" ++ @embedFile("scss/references.scm") },
    .{ .id = .protobuf, .extensions = &.{".proto"}, .filenames = &.{}, .query = @embedFile("protobuf/outline.scm") ++ "\n" ++ @embedFile("protobuf/references.scm") },
    .{ .id = .cmake, .extensions = &.{".cmake"}, .filenames = &.{"CMakeLists.txt"}, .query = @embedFile("cmake/outline.scm") ++ "\n" ++ @embedFile("cmake/references.scm") },
    .{ .id = .sql, .extensions = &.{ ".sql", ".pgsql" }, .filenames = &.{}, .query = @embedFile("sql/outline.scm") ++ "\n" ++ @embedFile("sql/references.scm") },
    .{ .id = .java, .ignore_patterns = @import("java/ignore.zig").patterns, .extensions = &.{".java"}, .filenames = &.{}, .query = @embedFile("java/outline.scm") ++ "\n" ++ @embedFile("java/references.scm") },
    .{ .id = .php, .ignore_patterns = @import("php/ignore.zig").patterns, .extensions = &.{ ".php", ".phtml", ".php3", ".php4", ".php5", ".phps" }, .filenames = &.{}, .query = @embedFile("php/outline.scm") ++ "\n" ++ @embedFile("php/references.scm") },
    .{ .id = .r, .ignore_patterns = @import("r/ignore.zig").patterns, .extensions = &.{ ".r", ".R" }, .filenames = &.{}, .query = @embedFile("r/outline.scm") ++ "\n" ++ @embedFile("r/references.scm") },
    .{ .id = .markdown_inline, .extensions = &.{}, .query = @embedFile("markdown/inline.scm") ++ "\n" ++ @embedFile("markdown/references.scm") },
    .{ .id = .dart, .ignore_patterns = @import("dart/ignore.zig").patterns, .extensions = &.{".dart"}, .query = @embedFile("dart/outline.scm") ++ "\n" ++ @embedFile("dart/references.scm") },
    .{ .id = .powershell, .extensions = &.{ ".ps1", ".psm1", ".psd1" }, .query = @embedFile("powershell/outline.scm") ++ "\n" ++ @embedFile("powershell/references.scm") },
    .{ .id = .astro, .ignore_patterns = @import("astro/ignore.zig").patterns, .extensions = &.{".astro"}, .query = @embedFile("astro/outline.scm") ++ "\n" ++ @embedFile("html/references.scm") },
    .{ .id = .nix, .extensions = &.{".nix"}, .query = @embedFile("nix/outline.scm") ++ "\n" ++ @embedFile("nix/references.scm") },
};

comptime {
    if (descriptors.len != @typeInfo(Id).@"enum".field_names.len) @compileError("Every language needs a descriptor");

    for (descriptors, 0..) |descriptor, index| {
        if (@backingInt(descriptor.id) != index) @compileError("Language descriptors must follow Id order");
    }
}

const filename_map = detectionMap("filenames");
const extension_map = detectionMap("extensions");

fn detectionMap(comptime field: []const u8) std.StaticStringMap(Id) {
    comptime {
        @setEvalBranchQuota(20000);
        var count: usize = 0;

        for (descriptors) |descriptor| count += @field(descriptor, field).len;

        var entries: [count]struct { []const u8, Id } = undefined;
        var index: usize = 0;

        for (descriptors) |descriptor| {
            for (@field(descriptor, field)) |key| {
                entries[index] = .{ key, descriptor.id };
                index += 1;
            }
        }

        return .initComptime(entries);
    }
}

pub fn get(id: Id) Descriptor {
    return descriptors[@backingInt(id)];
}

/// Exact filename rules precede case-sensitive extensions. C-compatible .h files
/// default to C. An explicit Input.language always overrides automatic detection.
pub fn detect(path: []const u8) ?Id {
    const filename = std.fs.path.basename(path);

    if (filename_map.get(filename)) |id| return id;

    if (std.ascii.startsWithIgnoreCase(filename, "Dockerfile.") or std.ascii.startsWithIgnoreCase(filename, "Containerfile.")) return .dockerfile;
    const extension = std.fs.path.extension(path);

    return extension_map.get(extension);
}

/// Filename rules remain authoritative. Only extensionless files use shebangs.
pub fn detectSource(path: []const u8, source: ?[]const u8) ?Id {
    if (detect(path)) |language| return language;
    if (std.fs.path.extension(path).len != 0) return null;
    const text = source orelse return null;
    if (!std.mem.startsWith(u8, text, "#!")) return null;
    const end = std.mem.indexOfScalar(u8, text, '\n') orelse text.len;
    var words = std.mem.tokenizeAny(u8, text[2..end], " \t\r");
    var interpreter = std.fs.path.basename(words.next() orelse return null);
    if (std.mem.eql(u8, interpreter, "env")) {
        while (words.next()) |word| {
            if (std.mem.eql(u8, word, "-S") or std.mem.eql(u8, word, "--split-string") or std.mem.eql(u8, word, "--")) continue;
            if (std.mem.indexOfScalar(u8, word, '=') != null) continue;
            if (std.mem.startsWith(u8, word, "-")) return null;
            interpreter = std.fs.path.basename(word);
            break;
        }
    }

    if (std.mem.eql(u8, interpreter, "python") or std.mem.eql(u8, interpreter, "python3") or std.mem.startsWith(u8, interpreter, "python3.")) return .python;
    if (std.mem.eql(u8, interpreter, "node") or std.mem.eql(u8, interpreter, "nodejs") or std.mem.eql(u8, interpreter, "bun") or std.mem.eql(u8, interpreter, "deno")) return .javascript;
    if (std.mem.eql(u8, interpreter, "bash") or std.mem.eql(u8, interpreter, "sh") or std.mem.eql(u8, interpreter, "dash")) return .bash;
    if (std.mem.eql(u8, interpreter, "ruby")) return .ruby;
    if (std.mem.eql(u8, interpreter, "elixir")) return .elixir;
    if (std.mem.eql(u8, interpreter, "dart")) return .dart;
    if (std.mem.eql(u8, interpreter, "pwsh") or std.mem.eql(u8, interpreter, "powershell")) return .powershell;
    if (std.mem.eql(u8, interpreter, "Rscript")) return .r;
    if (std.mem.eql(u8, interpreter, "lua") or std.mem.startsWith(u8, interpreter, "lua5.")) return .lua;
    if (std.mem.eql(u8, interpreter, "scala")) return .scala;

    return null;
}

pub extern "c" fn tree_sitter_zig() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_c() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_cpp() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_rust() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_swift() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_go() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_html() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_json() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_javascript() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_markdown() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_python() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_elixir() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_kotlin() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_vue() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_svelte() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_typescript() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_tsx() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_toml() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_yaml() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_bash() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_c_sharp() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_lua() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_ruby() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_scala() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_graphql() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_hcl() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_containerfile() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_make() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_just() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_rst() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_css() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_scss() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_proto() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_cmake() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_sql() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_java() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_php() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_r() ?*const ts.TSLanguage;

pub extern "c" fn tree_sitter_dart() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_powershell() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_astro() ?*const ts.TSLanguage;
pub extern "c" fn tree_sitter_nix() ?*const ts.TSLanguage;
extern fn tree_sitter_markdown_inline() ?*const ts.TSLanguage;

/// Declaration indexing policy shared by related language families.
pub const SymbolInfo = struct {
    family: @import("../analysis/references.zig").ImportKind,
    namespaces: bool = false,
    namespace_symbols: bool = true,
    unqualified: bool = false,
};

pub fn symbolInfo(id: Id) ?SymbolInfo {
    return switch (id) {
        .cpp => .{ .family = .cpp },
        .java, .kotlin, .scala => .{ .family = .jvm, .namespaces = true, .namespace_symbols = false },
        .csharp => .{ .family = .dotnet, .namespaces = true, .namespace_symbols = false },
        .elixir => .{ .family = .elixir, .namespaces = true },
        .php => .{ .family = .php },
        .ruby => .{ .family = .ruby },
        .sql => .{ .family = .sql, .unqualified = true },
        .graphql => .{ .family = .graphql },
        .make => .{ .family = .make },
        .cmake => .{ .family = .cmake },
        .just => .{ .family = .just },
        else => null,
    };
}
