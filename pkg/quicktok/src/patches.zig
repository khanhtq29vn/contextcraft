//! Adapt pinned upstream sources without changing the tokenizer algorithm.

const std = @import("std");

pub fn prepare(b: *std.Build, dependency: *std.Build.Dependency) *std.Build.Step.WriteFile {
    const generated = b.addWriteFiles();
    var source_dir = dependency.builder.root.openDir(b.graph.io, ".", .{}) catch
        @panic("unable to open Quicktok sources");
    defer source_dir.close(b.graph.io);
    const header = source_dir.readFileAlloc(b.graph.io, "include/quicktok.hpp", b.allocator, .limited(1 << 20)) catch
        @panic("unable to read Quicktok header");
    _ = generated.add("quicktok.hpp", replaceOnce(
        b,
        header,
        "    // explicit paths",
        "    static Tokenizer load_embedded(bool o200k);\n    // explicit paths",
    ));

    const vocab = source_dir.readFileAlloc(b.graph.io, "src/bpe.hpp", b.allocator, .limited(1 << 20)) catch
        @panic("unable to read Quicktok vocabulary builder");
    const without_local = replaceOnce(b, vocab, "        Vocab V; V.n = n;\n", "");
    const with_builder = replaceOnce(
        b,
        without_local,
        "        // all/tstart + b2id, by id order",
        \\        return from_tokens(std::move(tb), path);
        \\    }
        \\    static Vocab from_tokens(std::vector<std::string> tb, const char* path = "<embedded>") {
        \\        const uint32_t n = static_cast<uint32_t>(tb.size());
        \\        Vocab V; V.n = n;
        \\        // all/tstart + b2id, by id order
        ,
    );
    _ = generated.add("bpe.hpp", frozenVocab(b, with_builder));
    _ = generated.addCopyFile(dependency.path("src/quicktok.cpp"), "quicktok.cpp");
    _ = generated.addCopyFile(dependency.path("src/trie2_mb.cpp"), "trie2_mb.cpp");

    return generated;
}

fn replaceOnce(b: *std.Build, input: []const u8, needle: []const u8, replacement: []const u8) []const u8 {
    if (std.mem.count(u8, input, needle) != 1) @panic("Quicktok source changed; review the memory loader integration");

    return std.mem.replaceOwned(u8, b.allocator, input, needle, replacement) catch @panic("out of memory");
}

// Keep the pinned upstream algorithm unchanged. Only construction is host-only.
// Runtime tables are byte-backed views on little-endian targets and decoded vectors
// on big-endian targets. Mutable memo caches remain ordinary owned vectors.
fn frozenVocab(b: *std.Build, input: []const u8) []const u8 {
    const includes = replaceOnce(b, input, "#include <vector>", "#include <vector>\n#include <bit>\n#include <span>\n#include <type_traits>");
    var source = includes;
    const fields = [_][]const u8{
        "std::vector<uint8_t> all;",
        "std::vector<uint32_t> tstart;",
        "std::vector<uint8_t> tlen;",
        "std::vector<uint64_t> etab;",
        "std::vector<uint32_t> r2node, r2best;",
        "std::vector<uint32_t> tnode_tok;",
        "std::vector<uint32_t> npm;",
        "std::vector<std::pair<uint32_t,uint32_t>> split;",
        "std::vector<uint64_t> plk;",
        "std::vector<uint64_t> e2;",
        "std::vector<uint64_t> otab;",
        "std::vector<uint32_t> r3node, r3best;",
    };

    for (fields) |field| {
        const typed = std.mem.replaceOwned(u8, b.allocator, field, "std::vector<", "Table<") catch @panic("out of memory");
        const replacement = std.mem.replaceOwned(u8, b.allocator, typed, "std::pair<uint32_t,uint32_t>", "TokenPair") catch @panic("out of memory");
        source = replaceOnce(b, source, field, replacement);
    }

    source = replaceOnce(b, source, "    inline void pl_put(", "#ifdef QUICKTOK_TABLE_GENERATOR\n    inline void pl_put(");
    source = replaceOnce(b, source, "    // ---- edge-slot pack/unpack ----", "#endif\n    // ---- edge-slot pack/unpack ----");
    source = replaceOnce(b, source, "    // ---- construction ----", "#ifdef QUICKTOK_TABLE_GENERATOR\n    // ---- construction ----");
    source = replaceOnce(b, source, "    inline uint32_t find_id(", "#endif\n    inline uint32_t find_id(");
    source = replaceOnce(b, source, "    static Vocab load(", "#ifdef QUICKTOK_TABLE_GENERATOR\n    static Vocab load(");

    source = replaceOnce(b, source, "\n};\n",
        \\
        \\#else
        \\    static Vocab load(const char*) {
        \\        throw std::runtime_error("quicktok: only embedded counting tables are supported");
        \\    }
        \\#endif
        \\};
        \\
    );

    return replaceOnce(b, source, "struct Vocab {", @embedFile("frozen_table.hpp") ++ "\nstruct Vocab {");
}
