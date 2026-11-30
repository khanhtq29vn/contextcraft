// Runtime consumes only immutable embedded tables through the opaque C API.
#include "quicktok.cpp"
#include "tokenizer.h"
#include "table_reader.hpp"

struct qt_tokenizer {
    quicktok::Tokenizer tokenizer;
    explicit qt_tokenizer(quicktok::Tokenizer&& value) : tokenizer(std::move(value)) {}
};

namespace {
using quicktok_tables::Reader;

bool power_of_two(size_t n) { return n != 0 && (n & (n - 1)) == 0; }

quicktok::detail::Vocab load_tables(std::string_view bytes, bool o200k) {
    if (reinterpret_cast<uintptr_t>(bytes.data()) % quicktok_tables::alignment != 0) throw std::runtime_error("quicktok: unaligned embedded tables");
    Reader r(bytes);
    if (r.take(quicktok_tables::magic.size()) != quicktok_tables::magic) throw std::runtime_error("quicktok: incompatible embedded tables");
    quicktok::detail::Vocab v;
    v.n = r.u32();
    if (v.n != (o200k ? 199998u : 100256u)) throw std::runtime_error("quicktok: wrong vocabulary");
    for (auto& child : v.root_child) child = r.u32();
    v.e2tb = r.u32();
    v.all = r.table<uint8_t>();
    v.tstart = r.table<uint32_t>();
    v.tlen = r.table<uint8_t>();
    v.etab = r.table<uint64_t>();
    v.r2node = r.table<uint32_t>();
    v.r2best = r.table<uint32_t>();
    v.tnode_tok = r.table<uint32_t>();
    v.npm = r.table<uint32_t>();
    v.split = r.table<quicktok::detail::TokenPair>();
    if (v.split.size() != v.n) throw std::runtime_error("quicktok: bad split table");
    v.plk = r.table<uint64_t>();
    v.e2 = r.table<uint64_t>();
    v.otab = r.table<uint64_t>();
    v.r3node = r.table<uint32_t>();
    v.r3best = r.table<uint32_t>();
    r.finish();
    if (v.tstart.size() != v.n + 1 || v.tlen.size() != v.n || v.npm.size() != v.n ||
        v.r2node.size() != 65536 || v.r2best.size() != 65536 || v.r3node.size() != 65536 || v.r3best.size() != 65536 ||
        !power_of_two(v.etab.size()) || !power_of_two(v.plk.size()) || !power_of_two(v.e2.size()) || !power_of_two(v.otab.size()) ||
        v.etab.size() > UINT32_MAX || v.plk.size() > UINT32_MAX || v.e2.size() > UINT32_MAX || v.otab.size() > UINT32_MAX ||
        v.tnode_tok.empty() || v.tnode_tok.size() >= (1u << 20) || v.e2tb > 36 || (uint64_t{1} << (36 - v.e2tb)) != v.e2.size())
        throw std::runtime_error("quicktok: bad embedded table dimensions");
    v.emask = static_cast<uint32_t>(v.etab.size() - 1);
    v.plmask = static_cast<uint32_t>(v.plk.size() - 1);
    v.e2mask = static_cast<uint32_t>(v.e2.size() - 1);
    v.omask = static_cast<uint32_t>(v.otab.size() - 1);
    v.ivmask = (1u << IVBITS) - 1;
    v.wide_ids = v.n > (1u << 17);
    if (v.wide_ids) v.ivmw.assign(1u << IVBITS_W, 0); else v.ivm.assign(1u << IVBITS, 0);
    // b2id is a construction/encode helper. Ordinary count uses the frozen trie,
    // so the count-only API needs neither its strings nor its hash table.
    return v;
}

void load_ranges(Reader& reader, std::vector<uint32_t>& lo, std::vector<uint32_t>& hi,
                 std::vector<uint8_t>& bmp, uint8_t bit) {
    const uint32_t count = reader.u32();
    if (count > 100000 || count > reader.size() / 8) throw std::runtime_error("quicktok: bad Unicode ranges");
    lo.resize(count); hi.resize(count);
    for (uint32_t i = 0; i < count; ++i) {
        const uint32_t first = reader.u32(), last = reader.u32();
        if (first > last || last > 0x10ffff || (i && first <= hi[i - 1])) throw std::runtime_error("quicktok: bad Unicode range");
        lo[i] = first; hi[i] = last;
        for (uint32_t cp = first; cp <= last && cp < 65536; ++cp) bmp[cp] |= bit;
    }
}

} // namespace

extern "C" {
extern const uint8_t qt_cl100k_tables[];
extern const size_t qt_cl100k_tables_len;
extern const uint8_t qt_o200k_tables[];
extern const size_t qt_o200k_tables_len;
extern const uint8_t qt_cl100k_classes[];
extern const size_t qt_cl100k_classes_len;
extern const uint8_t qt_o200k_classes[];
extern const size_t qt_o200k_classes_len;
}

namespace quicktok {
Tokenizer Tokenizer::load_embedded(bool o200k) {
    const auto* data = o200k ? qt_o200k_tables : qt_cl100k_tables;
    const size_t size = o200k ? qt_o200k_tables_len : qt_cl100k_tables_len;
    Tokenizer tokenizer;
    tokenizer.impl->V = load_tables({reinterpret_cast<const char*>(data), size}, o200k);
    tokenizer.impl->name = o200k ? "o200k_base" : "cl100k_base";
    tokenizer.impl->o200k = o200k;
    const auto* classes = o200k ? qt_o200k_classes : qt_cl100k_classes;
    const size_t classes_size = o200k ? qt_o200k_classes_len : qt_cl100k_classes_len;
    Reader reader({reinterpret_cast<const char*>(classes), classes_size});
    if (o200k) {
        auto& table = tokenizer.impl->UO;
        table.bmp.assign(65536, 0);
        for (unsigned i = 0; i < 5; ++i) load_ranges(reader, table.lo[i], table.hi[i], table.bmp, static_cast<uint8_t>(1u << i));
    } else {
        auto& table = tokenizer.impl->U;
        table.bmp.assign(65536, 0);
        load_ranges(reader, table.Llo, table.Lhi, table.bmp, 1);
        load_ranges(reader, table.Nlo, table.Nhi, table.bmp, 2);
        load_ranges(reader, table.Slo, table.Shi, table.bmp, 4);
        for (unsigned i = 0; i < 128; ++i) table.a[i] = table.bmp[i];
    }
    reader.finish();
    return tokenizer;
}
} // namespace quicktok

extern "C" qt_tokenizer* qt_load_embedded(int o200k) {
    if (o200k != 0 && o200k != 1) return nullptr;
    try { return new qt_tokenizer(quicktok::Tokenizer::load_embedded(o200k != 0)); }
    catch (...) { return nullptr; }
}

extern "C" void qt_tokenizer_free(qt_tokenizer* tokenizer) { delete tokenizer; }
extern "C" size_t qt_count(const qt_tokenizer* tokenizer, const char* text, size_t length) {
    if (!tokenizer || (!text && length) || length > UINT32_MAX) return SIZE_MAX;
    try { return tokenizer->tokenizer.count({text ? text : "", length}); }
    catch (...) { return SIZE_MAX; }
}
