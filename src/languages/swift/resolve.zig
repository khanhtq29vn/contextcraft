const std = @import("std");
const File = @import("../../repo/File.zig");
const Model = @import("../../project/Model.zig");

pub const cardinality: @import("../../resolve/Candidates.zig").Cardinality = .multiple;

pub fn candidatesFor(allocator: std.mem.Allocator, model: Model, sources: []const File, importer: File.Id, module_name: []const u8, candidates: *std.ArrayList(File.Id)) !void {
    for (model.projects) |project| {
        if (project.kind != .swift) continue;
        for (project.targets) |target| {
            if (std.mem.indexOfScalar(File.Id, target.files, importer) == null) continue;

            for (target.dependencies) |dependency| {
                if (target.id != null) {
                    for (model.projects) |other| {
                        if (other.kind != .swift) continue;
                        if (dependency.package) |manifest| {
                            if (!std.mem.eql(u8, sources[other.manifest].path, manifest)) continue;
                        } else if (other.manifest != project.manifest) continue;
                        for (other.targets) |candidate| {
                            const id = candidate.id orelse continue;
                            if (std.mem.eql(u8, id, dependency.name) and std.mem.eql(u8, candidate.name, module_name)) try candidates.appendSlice(allocator, candidate.files);
                        }
                    }
                    continue;
                }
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
}

pub fn connectPeers(allocator: std.mem.Allocator, model: Model, edges: *std.ArrayList(@import("../../graph/Graph.zig").Edge)) !void {
    // SwiftPM keeps its existing compilation-unit peers. Xcode membership scopes
    // explicit target imports without creating a quadratic clique per target.
    for (model.projects) |project| {
        if (project.kind != .swift) continue;

        for (project.targets) |target| {
            if (target.id != null) continue;
            for (target.files) |from| {
                for (target.files) |to| {
                    if (from != to) try edges.append(allocator, .{ .importer = from, .dependency = to });
                }
            }
        }
    }
}
