const std = @import("std");
const File = @import("../../repo/File.zig");
const Model = @import("../../project/Model.zig");

pub const cardinality: @import("../../resolve/Candidates.zig").Cardinality = .unique;

pub fn candidatesFor(allocator: std.mem.Allocator, model: Model, importer: File.Id, name: []const u8, candidates: *std.ArrayList(File.Id)) !void {
    const owner = model.owners[importer] orelse return;

    for (model.projects[owner].targets) |target| {
        if (std.mem.eql(u8, target.name, name)) {
            if (target.root_file) |file| try candidates.append(allocator, file);
        }
    }

    for (model.projects[owner].dependencies) |dependency| {
        if (!std.mem.eql(u8, dependency.alias, name)) continue;

        for (model.projects) |other| {
            if (other.kind != .zig or !std.mem.eql(u8, other.root, dependency.root)) continue;

            for (other.targets) |target| {
                if (std.mem.eql(u8, target.name, name)) {
                    if (target.root_file) |file| try candidates.append(allocator, file);
                }
            }
        }
    }
}
