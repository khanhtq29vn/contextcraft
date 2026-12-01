const std = @import("std");
const cli = @import("cli.zig");
const Diagnostic = @import("cli/Diagnostic.zig");

pub fn main(init: std.process.Init) void {
    const code = cli.run(init) catch |err| {
        if (err == error.Canceled) std.process.exit(130);
        if (err == error.BrokenPipe) std.process.exit(141);
        std.debug.print("contextcraft: error: {s}\n", .{Diagnostic.describe(err)});
        std.process.exit(1);
    };
    if (code != 0) std.process.exit(code);
}
