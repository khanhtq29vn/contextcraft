//! Provider dispatch and shared ownership. Language rules live under languages/.

const std = @import("std");
const File = @import("../repo/File.zig");
const Model = @import("Model.zig");
const Context = @import("DiscoveryContext.zig");
const paths = @import("../repo/path.zig");

const providers = @import("../languages/projects.zig").providers;

pub fn discover(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File) ![]const Model.Project {
    var projects: std.ArrayList(Model.Project) = .empty;

    for (sources, 0..) |file, id| {
        const name = std.fs.path.basename(file.path);
        const source = file.source orelse continue;
        inline for (providers) |provider| {
            if (provider.handler.matches(name)) {
                const root = paths.directory(file.path);
                var duplicate = false;
                if (comptime @hasDecl(provider.handler, "unique_root")) for (projects.items) |project| {
                    if (project.kind == provider.kind and std.mem.eql(u8, project.root, root)) {
                        duplicate = true;
                        break;
                    }
                };

                if (!duplicate) {
                    var context: Context = .{ .storage = storage, .scratch = scratch, .sources = sources, .project = .{ .kind = provider.kind, .root = root, .name = std.fs.path.basename(root), .manifest = id } };
                    if (try provider.handler.read(&context, source, name)) try projects.append(storage, try context.finish());
                }

                break;
            }
        }
    }

    return projects.toOwnedSlice(storage);
}
