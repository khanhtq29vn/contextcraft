//! Repository discovery and source ownership.

pub const File = @import("repo/File.zig");

pub const Input = File.Input;
pub const Id = File.Id;
pub const Index = @import("repo/Index.zig");
pub const Snapshot = @import("repo/Snapshot.zig");
pub const path = @import("repo/path.zig");
pub const scan = @import("repo/scan.zig");
