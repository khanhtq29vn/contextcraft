// Host-only construction. Zig caches the output and embeds it in the package.
#define QUICKTOK_TABLE_GENERATOR
#include "quicktok.cpp"
#include "table_reader.hpp"
#include <array>
#include <fstream>
#include <unordered_set>

namespace {
using quicktok_tables::Reader;

quicktok::detail::Vocab load_vocab(std::string_view bytes) {
    Reader reader(bytes);
    const uint32_t count = reader.u32();
    if (count < 256 || count > (1u << 18) || count > reader.size() / 7) throw std::runtime_error("quicktok: bad vocabulary size");
    std::vector<std::string> tokens(count);
    std::vector<bool> seen(count, false);
    std::array<bool, 256> byte_tokens{};
    std::unordered_set<std::string_view> unique;
    unique.reserve(count);
    for (uint32_t i = 0; i < count; ++i) {
        const uint16_t size = reader.integer<uint16_t>();
        if (size == 0 || size > 255) throw std::runtime_error("quicktok: bad token length");
        const auto token = reader.take(size);
        if (!unique.insert(token).second) throw std::runtime_error("quicktok: duplicate token");
        const uint32_t rank = reader.u32();
        if (rank >= count || seen[rank]) throw std::runtime_error("quicktok: bad token rank");
        seen[rank] = true;
        tokens[rank] = token;
        if (size == 1) byte_tokens[static_cast<uint8_t>(token[0])] = true;
    }
    reader.finish();
    for (bool present : byte_tokens) if (!present) throw std::runtime_error("quicktok: missing byte token");
    return quicktok::detail::Vocab::from_tokens(std::move(tokens));
}

class Writer {
    std::ofstream output;
public:
    explicit Writer(const char* path) : output(path, std::ios::binary) {
        if (!output) throw std::runtime_error("quicktok: cannot create table file");
        output.write(quicktok_tables::magic.data(), quicktok_tables::magic.size());
    }
    template<class T> void integer(T value) {
        static_assert(std::is_unsigned_v<T>);
        for (size_t i = 0; i < sizeof(T); ++i) output.put(static_cast<char>(value >> (8 * i)));
    }
    void align_table() {
        while (static_cast<uint64_t>(output.tellp()) % quicktok_tables::alignment != 0) output.put('\0');
    }
    template<class T> void vector(const std::vector<T>& values) {
        if (values.size() > UINT32_MAX) throw std::runtime_error("quicktok: table too large");
        integer(static_cast<uint32_t>(values.size()));
        align_table();
        for (const auto value : values) integer(value);
    }
    void finish() {
        output.flush();
        if (!output) throw std::runtime_error("quicktok: failed writing table file");
    }
};

void build_tables(const char* input, const char* output) {
    std::ifstream file(input, std::ios::binary);
    if (!file) throw std::runtime_error("quicktok: cannot open vocabulary");
    const std::string bytes((std::istreambuf_iterator<char>(file)), {});
    const auto v = load_vocab(bytes);
    Writer w(output);
    w.integer(v.n);
    for (const auto child : v.root_child) w.integer(child);
    w.integer(v.e2tb);
    w.vector(v.all);
    w.vector(v.tstart);
    w.vector(v.tlen);
    w.vector(v.etab);
    w.vector(v.r2node);
    w.vector(v.r2best);
    w.vector(v.tnode_tok);
    w.vector(v.npm);
    w.integer(static_cast<uint32_t>(v.split.size()));
    w.align_table();
    for (const auto& pair : v.split) { w.integer(pair.first); w.integer(pair.second); }
    w.vector(v.plk);
    w.vector(v.e2);
    w.vector(v.otab);
    w.vector(v.r3node);
    w.vector(v.r3best);
    w.finish();
}

} // namespace

int main(int argc, char** argv) {
    if (argc != 3) return 2;
    try { build_tables(argv[1], argv[2]); return 0; }
    catch (const std::exception& error) { std::fprintf(stderr, "%s\n", error.what()); return 1; }
}
