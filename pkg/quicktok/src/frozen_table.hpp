// Included inside quicktok::detail by the generated upstream integration.
// The host owns mutable tables while constructing them. Runtime little-endian
// tables borrow immutable bytes and copy each value into a live typed object.
struct TokenPair { uint32_t first, second; };
static_assert(sizeof(TokenPair) == 8 && std::is_trivially_copyable_v<TokenPair>);

#ifdef QUICKTOK_TABLE_GENERATOR
template<class T> using Table = std::vector<T>;
#else
template<class T> class FrozenTable {
    const uint8_t* bytes_ = nullptr;
    size_t count_ = 0;

public:
    FrozenTable() = default;
    FrozenTable(const uint8_t* bytes, size_t count) : bytes_(bytes), count_(count) {}

    size_t size() const { return count_; }
    bool empty() const { return count_ == 0; }

    T operator[](size_t index) const {
        static_assert(std::is_trivially_copyable_v<T>);
        T value;
        std::memcpy(&value, bytes_ + index * sizeof(T), sizeof(T));
        return value;
    }

    // Only byte tables expose a pointer. Wider values must use operator[].
    const uint8_t* data() const requires std::is_same_v<T, uint8_t> {
        return bytes_;
    }
};

static_assert(std::endian::native == std::endian::little || std::endian::native == std::endian::big);
template<class T> using Table = std::conditional_t<
    std::endian::native == std::endian::little, FrozenTable<T>, std::vector<T>>;
#endif
