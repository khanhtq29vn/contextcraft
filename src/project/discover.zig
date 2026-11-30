//! Independent project providers share a small immutable metadata Model.

const std = @import("std");
const Index = @import("../repo/Index.zig");
const File = @import("../repo/File.zig");
const Model = @import("Model.zig");

/// Model fields use storage or borrow sources. Scratch never escapes.
pub fn discover(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, index: *const Index, diagnostic: ?*?@import("../Diagnostic.zig")) !Model {
    var projects: std.ArrayList(Model.Project) = .empty;
    const cargo = try @import("../languages/rust/project.zig").discover(storage, scratch, sources, index, diagnostic);

    try projects.appendSlice(storage, cargo.projects);
    try projects.appendSlice(storage, try @import("../languages/swift/project.zig").discover(storage, scratch, sources, index));
    try projects.appendSlice(storage, try @import("../languages/zig/project.zig").discover(storage, scratch, sources, index));
    try projects.appendSlice(storage, try @import("../languages/javascript/project.zig").discover(storage, scratch, sources, index));
    try projects.appendSlice(storage, try @import("providers.zig").discover(storage, scratch, sources));
    const owners = try @import("ownership.zig").assign(storage, scratch, sources, projects.items);
    const workspaces = try @import("workspaces.zig").discover(storage, scratch, sources, projects.items, cargo.workspaces);

    return .{ .projects = try projects.toOwnedSlice(storage), .workspaces = workspaces, .owners = owners };
}
