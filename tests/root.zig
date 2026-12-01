//! Integration suites use shared source fixtures rather than module internals.
test {
    _ = @import("languages_test.zig");
    _ = @import("new_languages_test.zig");
    _ = @import("projects_test.zig");
}
