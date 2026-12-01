const message = @import("message.zig");

pub fn hello(value: u32) u32 {
    return message.increment(value);
}
