//! Node package and TypeScript configuration metadata. No configuration is executed.

const std = @import("std");
const File = @import("../../repo/File.zig");
const json = @import("../../manifest/json.zig");
const r = @import("../../project/metadata.zig");
const Model = @import("../../project/Model.zig");
const Index = @import("../../repo/Index.zig");

pub const supported_languages: []const @import("../registry.zig").Id = &.{ .javascript, .typescript, .tsx, .vue, .svelte, .astro, .html, .css, .scss, .json };

pub fn discover(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, index: *const Index) ![]const Model.Project {
    var projects: std.ArrayList(Model.Project) = .empty;

    for (sources, 0..) |file, id| {
        const basename = std.fs.path.basename(file.path);
        if (!std.mem.eql(u8, basename, "package.json") and !std.mem.eql(u8, basename, "tsconfig.json") and !std.mem.eql(u8, basename, "jsconfig.json")) continue;
        const source = file.source orelse continue;
        const parsed = json.parse(scratch, source) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => continue,
        };

        defer parsed.deinit();
        const root = r.path.directory(file.path);
        if (!std.mem.eql(u8, basename, "package.json")) {
            const package_path = try r.path.normalize(scratch, root, "package.json") orelse continue;
            if (index.get(package_path) != null) continue;
        }

        var project: Model.Project = .{ .kind = .javascript, .root = root, .name = try r.copy(storage, r.string(r.get(parsed.value, "name")) orelse std.fs.path.basename(root)), .manifest = id };
        var dependencies: std.ArrayList(Model.Dependency) = .empty;

        for ([_][]const u8{ "dependencies", "devDependencies", "peerDependencies", "optionalDependencies" }) |key| {
            const object = r.get(parsed.value, key) orelse continue;
            if (object != .object) continue;
            var iterator = object.object.iterator();

            while (iterator.next()) |item| {
                const spec = r.string(item.value_ptr.*) orelse continue;
                var dep = try r.localDependency(storage, root, item.key_ptr.*, spec);
                if (std.mem.eql(u8, key, "devDependencies")) dep.usage = .development;
                try dependencies.append(storage, dep);
            }
        }

        project.dependencies = try dependencies.toOwnedSlice(storage);
        const workspaces = r.get(parsed.value, "workspaces");
        project.workspace_patterns = try r.strings(storage, if (workspaces != null and workspaces.? == .object) r.get(workspaces.?, "packages") else workspaces);
        var entries: std.ArrayList([]const u8) = .empty;

        for ([_][]const u8{ "source", "module", "main", "types", "typings" }) |key| if (r.string(r.get(parsed.value, key))) |value| {
            if (try r.path.normalize(storage, root, value)) |path| try entries.append(storage, path);
        };

        project.entry_points = try entries.toOwnedSlice(storage);
        var exports: std.ArrayList(Model.Export) = .empty;
        if (r.get(parsed.value, "exports")) |value| {
            project.exports_declared = true;
            try readExports(storage, root, ".", value, .all, &exports, 0);
        }

        if (r.get(parsed.value, "imports")) |value| try readExports(storage, root, "#", value, .all, &exports, 0);
        project.exports = try exports.toOwnedSlice(storage);
        var mappings: std.ArrayList(Model.Mapping) = .empty;
        if (std.mem.eql(u8, basename, "package.json")) {
            for ([_][]const u8{ "tsconfig.json", "jsconfig.json" }) |name| {
                const path = try r.path.normalize(scratch, root, name) orelse continue;
                const config_id = index.get(path) orelse continue;
                try @import("../typescript/config.zig").read(storage, scratch, sources, index, config_id, &project, &mappings, 0);

                break;
            }
        } else try @import("../typescript/config.zig").read(storage, scratch, sources, index, id, &project, &mappings, 0);

        project.mappings = try mappings.toOwnedSlice(storage);
        try projects.append(storage, project);
    }

    // pnpm stores workspace patterns in a sibling YAML manifest.
    for (projects.items) |*project| {
        const workspace_path = try r.path.normalize(scratch, project.root, "pnpm-workspace.yaml") orelse continue;
        const workspace_id = index.get(workspace_path) orelse continue;
        const yaml = @import("../../manifest/yaml.zig").parse(scratch, sources[workspace_id].source orelse continue) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => continue,
        };

        project.workspace_patterns = try r.strings(storage, r.get(yaml, "packages"));
    }

    return projects.toOwnedSlice(storage);
}

fn readExports(storage: std.mem.Allocator, root: []const u8, name: []const u8, value: r.Value, condition: @FieldType(Model.Export, "condition"), exports: *std.ArrayList(Model.Export), depth: usize) error{OutOfMemory}!void {
    if (depth > 16) return;

    switch (value) {
        .string => |target| if (std.mem.startsWith(u8, target, "./")) {
            if (try r.path.normalize(storage, root, target)) |path| try exports.append(storage, .{ .name = try r.copy(storage, name), .targets = try storage.dupe([]const u8, &.{path}), .condition = condition });
        },
        .array => |items| for (items.items) |item| {
            try readExports(storage, root, name, item, condition, exports, depth + 1);
        },
        .object => |object| {
            var iterator = object.iterator();

            while (iterator.next()) |item| {
                const key = item.key_ptr.*;
                if (std.mem.startsWith(u8, key, ".") or std.mem.startsWith(u8, key, "#")) {
                    try readExports(storage, root, key, item.value_ptr.*, condition, exports, depth + 1);
                } else if (std.mem.eql(u8, key, "require") or std.mem.eql(u8, key, "import") or std.mem.eql(u8, key, "default") or std.mem.eql(u8, key, "node") or std.mem.eql(u8, key, "types")) try readExports(storage, root, name, item.value_ptr.*, if (std.mem.eql(u8, key, "require")) .require else if (std.mem.eql(u8, key, "import")) .import else if (std.mem.eql(u8, key, "types")) .types else condition, exports, depth + 1);
            }
        },
        else => {},
    }
}
