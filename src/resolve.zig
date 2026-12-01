//! Project-aware resolution of repository-local dependencies.

pub const Options = @import("resolve/Options.zig");
pub const resolve = @import("resolve/resolve.zig").resolve;
