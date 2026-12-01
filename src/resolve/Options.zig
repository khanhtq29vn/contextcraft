/// Optional caller-owned error context. Reset by each analysis operation.
diagnostic: ?*?@import("../Diagnostic.zig") = null,

/// Repository-relative -I search roots, in precedence order.
include_directories: []const []const u8 = &.{},

/// Optional absolute repository root for translating compilation databases.
root_path: []const u8 = "",

/// Syntax workers: 0 chooses a bounded automatic count. 1 forces serial execution.
workers: usize = 0,
