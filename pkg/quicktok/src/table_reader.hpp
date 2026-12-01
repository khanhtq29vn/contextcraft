// Shared format for host-generated, aligned little-endian counting tables.
#pragma once
#include "bpe.hpp"
#include <bit>
#include <span>
#include <string_view>
#include <type_traits>

namespace quicktok_tables {
inline constexpr std::string_view magic = "QTKC0002";
inline constexpr size_t alignment = 8;

class Reader {
    std::span<const uint8_t> remaining;
public:
    explicit Reader(std::string_view bytes)
        : remaining(reinterpret_cast<const uint8_t*>(bytes.data()), bytes.size()) {}

    std::string_view take(size_t size) {
        if (size > remaining.size()) throw std::runtime_error("quicktok: truncated embedded data");
        const auto bytes = remaining.first(size);
        remaining = remaining.subspan(size);
        return {reinterpret_cast<const char*>(bytes.data()), bytes.size()};
    }
    template<class T> T integer() {
        static_assert(std::is_unsigned_v<T>);
        const auto bytes = take(sizeof(T));
        T value = 0;
        for (size_t i = 0; i < sizeof(T); ++i) value |= static_cast<T>(static_cast<uint8_t>(bytes[i])) << (8 * i);
        return value;
    }
    uint32_t u32() { return integer<uint32_t>(); }
    void align_table() {
        const auto address = reinterpret_cast<uintptr_t>(remaining.data());
        const size_t padding = (alignment - (address % alignment)) % alignment;
        for (const char byte : take(padding)) {
            if (byte != 0) throw std::runtime_error("quicktok: invalid table padding");
        }
    }
#ifndef QUICKTOK_TABLE_GENERATOR
    template<class T> quicktok::detail::Table<T> table() {
        static_assert(std::is_trivially_copyable_v<T> && alignof(T) <= alignment);
        const uint32_t count = u32();
        align_table();
        if (count > remaining.size() / sizeof(T)) throw std::runtime_error("quicktok: bad table length");
        if constexpr (std::endian::native == std::endian::little) {
            const auto bytes = take(static_cast<size_t>(count) * sizeof(T));
            return {reinterpret_cast<const uint8_t*>(bytes.data()), count};
        } else {
            std::vector<T> result(count);
            for (auto& value : result) {
                if constexpr (std::is_unsigned_v<T>) value = integer<T>();
                else { value.first = u32(); value.second = u32(); }
            }
            return result;
        }
    }
#endif
    void finish() const {
        if (!remaining.empty()) throw std::runtime_error("quicktok: trailing embedded data");
    }
    size_t size() const { return remaining.size(); }
};

} // namespace quicktok_tables
