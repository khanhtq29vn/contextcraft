const std = @import("std");
const File = @import("../../repo/File.zig");
const Model = @import("../../project/Model.zig");

pub const cardinality: @import("../../resolve/Candidates.zig").Cardinality = .multiple;

pub fn candidatesFor(allocator: std.mem.Allocator, model: Model, importer: File.Id, module_name: []const u8, candidates: *std.ArrayList(File.Id)) !void {
    const owner = model.owners[importer] orelse return;
    const project = model.projects[owner];

    for (project.targets) |target| {
        if (std.mem.indexOfScalar(File.Id, target.files, importer) == null) continue;

        for (target.dependencies) |dependency| {
            for (project.targets) |local| {
                if (dependency.package == null and std.mem.eql(u8, dependency.name, local.name) and std.mem.eql(u8, module_name, local.name)) try candidates.appendSlice(allocator, local.files);
            }

            for (project.dependencies) |declared| {
                if (dependency.package != null and !std.ascii.eqlIgnoreCase(dependency.package.?, declared.alias)) continue;

                for (model.projects) |other| {
                    if (other.kind != .swift or !std.mem.eql(u8, other.root, declared.root)) continue;

                    for (other.products) |product| {
                        if (!std.mem.eql(u8, product.name, dependency.name)) continue;

                        for (product.targets) |name| {
                            if (!std.mem.eql(u8, name, module_name)) continue;

                            for (other.targets) |local| {
                                if (std.mem.eql(u8, local.name, name)) try candidates.appendSlice(allocator, local.files);
                            }
                        }
                    }
                }
            }
        }
    }
}

pub fn connectPeers(allocator: std.mem.Allocator, model: Model, edges: *std.ArrayList(@import("../../graph/Graph.zig").Edge)) !void {
    // Swift files in one target share declarations without explicit imports.
    for (model.projects) |project| {
        if (project.kind != .swift) continue;

        for (project.targets) |target| {
            for (target.files) |from| {
                for (target.files) |to| {
                    if (from != to) try edges.append(allocator, .{ .importer = from, .dependency = to });
                }
            }
        }
    }
}
