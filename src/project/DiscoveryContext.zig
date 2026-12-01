//! Temporary manifest state. Source slices and storage allocations may escape.
//! This context and its scratch-backed arrays must not escape finish().

const std = @import("std");
const Model = @import("Model.zig");
const File = @import("../repo/File.zig");

const Context = @This();
storage: std.mem.Allocator,
scratch: std.mem.Allocator,
sources: []const File,
project: Model.Project,
roots: std.ArrayList([]const u8) = .empty,
dependencies: std.ArrayList(Model.Dependency) = .empty,

pub fn finish(self: *Context) !Model.Project {
    var result = self.project;
    result.source_roots = try self.storage.dupe([]const u8, self.roots.items);
    result.dependencies = try self.dependencies.toOwnedSlice(self.storage);

    return result;
}
