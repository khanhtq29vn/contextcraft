//! Path lookup whose keys borrow immutable File paths. Storage belongs to Analysis.

const std = @import("std");
const File = @import("File.zig");

const Index = @This();

paths: std.StringHashMapUnmanaged(File.Id) = .empty,

/// Storage must be an arena. Failed construction leaves partial allocations there.
pub fn init(storage: std.mem.Allocator, files: []const File) !Index {
    var index: Index = .{};
    const count = std.math.cast(u32, files.len) orelse return error.OutOfMemory;
    try index.paths.ensureTotalCapacity(storage, count);

    for (files, 0..) |file, id| {
        const entry = index.paths.getOrPutAssumeCapacity(file.path);
        if (entry.found_existing) return error.DuplicatePath;
        entry.value_ptr.* = id;
    }

    return index;
}

pub fn get(self: *const Index, path: []const u8) ?File.Id {
    return self.paths.get(path);
}
