//! Token counting backed by Quicktok and embedded vocabulary tables.

const std = @import("std");
const c = @import("quicktok_c");
const Error = @import("errors.zig").Error;

// C++ references these read-only symbols directly. Runtime callers cannot
// substitute arbitrary serialized tables through the opaque C API.
pub export const qt_cl100k_tables align(8) = @embedFile("cl100k.tables").*;
pub export const qt_cl100k_tables_len: usize = qt_cl100k_tables.len;
pub export const qt_o200k_tables align(8) = @embedFile("o200k.tables").*;
pub export const qt_o200k_tables_len: usize = qt_o200k_tables.len;
pub export const qt_cl100k_classes = @embedFile("uniclass.bin").*;
pub export const qt_cl100k_classes_len: usize = qt_cl100k_classes.len;
pub export const qt_o200k_classes = @embedFile("uniclass_o200k.bin").*;
pub export const qt_o200k_classes_len: usize = qt_o200k_classes.len;

pub const Encoding = enum {
    cl100k_base,
    o200k_base,
};

/// Owns a tokenizer. Concurrent counts are supported. `deinit` requires exclusive access.
/// Do not copy an initialized Tokenizer: copies would alias the same owned handle.
const Tokenizer = @This();

handle: ?*c.qt_tokenizer,

/// Loads prebuilt counting tables without runtime filesystem access.
pub fn init(encoding: Encoding) Error!Tokenizer {
    return .{
        .handle = c.qt_load_embedded(@intFromBool(encoding == .o200k_base)) orelse return error.TokenizerInitFailed,
    };
}

/// Counts UTF-8 text, treating special-token markers as ordinary text.
/// Embedded NUL bytes are preserved. Quicktok limits each input to 4 GiB minus 1.
pub fn count(self: *const Tokenizer, text: []const u8) Error!usize {
    const handle = self.handle orelse return error.TokenizerClosed;
    if (text.len > std.math.maxInt(u32)) return error.InputTooLarge;

    const tokens = c.qt_count(handle, text.ptr, text.len);
    if (tokens == std.math.maxInt(usize)) return error.TokenizationFailed;

    return tokens;
}

pub fn deinit(self: *Tokenizer) void {
    if (self.handle) |handle| {
        self.handle = null;
        c.qt_tokenizer_free(handle);
    }
}
