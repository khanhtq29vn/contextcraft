//! Public behavior suites live beside the modules they exercise.
test {
    _ = @import("memory_test.zig");
    _ = @import("Config_test.zig");
    _ = @import("secrets/redact_test.zig");
    _ = @import("repo/path_test.zig");
    _ = @import("repo/load_test.zig");
    _ = @import("context/format_test.zig");
    _ = @import("context/budget_test.zig");
    _ = @import("context/Scratch_test.zig");
}
