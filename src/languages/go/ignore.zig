//! Default exclusions for Go dependencies and generated files.

pub const patterns =
    \\**/vendor/
    \\**/go.sum
    \\**/go.work.sum
    \\**/*.test
    \\**/coverage.out
;
