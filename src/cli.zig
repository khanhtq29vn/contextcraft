//! Command-line interface, separate from the library module.

pub const run = @import("cli/run.zig").run;
pub const Args = @import("cli/Args.zig");

pub const usage = @import("cli/options.zig").usage;
