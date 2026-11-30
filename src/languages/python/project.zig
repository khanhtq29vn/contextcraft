//! Static local project metadata. Build tools are never executed.

const std = @import("std");
const r = @import("../../project/metadata.zig");
const Context = @import("../../project/DiscoveryContext.zig");
const toml = @import("../../manifest/toml.zig");

pub const supported_languages: []const @import("../registry.zig").Id = &.{.python};

pub fn read(context: *Context, source: []const u8, name: []const u8) !bool {
    if (std.mem.eql(u8, name, "setup.py") and !try @import("setup_script.zig").matches(context.scratch, source)) return false;

    const storage = context.storage;
    const scratch = context.scratch;
    var project = context.project;
    const root = project.root;
    const roots = &context.roots;
    const dependencies = &context.dependencies;
    try roots.appendSlice(scratch, &.{ root, try joined(storage, root, "src") });
    if (std.mem.eql(u8, name, "pyproject.toml")) {
        const doc = toml.parse(scratch, source) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => {
                project.incomplete = true;
                roots.clearRetainingCapacity();
                context.project = project;

                return true;
            },
        };

        defer doc.deinit();
        if (try toml.table(doc.value.get("project"))) |table| project.name = try r.copy(storage, try toml.string(table.get("name")) orelse project.name);
        if (try toml.table(doc.value.get("tool"))) |tool| {
            if (try toml.table(tool.get("setuptools"))) |setuptools| {
                if (try toml.table(setuptools.get("package-dir"))) |directories| {
                    var iterator = directories.iterator();

                    while (iterator.next()) |entry| if (try toml.string(entry.value_ptr.*)) |value| {
                        try roots.append(scratch, try joined(storage, root, value));
                    };
                }
            }

            if (try toml.table(tool.get("poetry"))) |poetry| {
                if (try toml.string(poetry.get("name"))) |value| project.name = try r.copy(storage, value);

                for (try toml.array(poetry.get("packages"))) |item| if (try toml.table(item)) |package| {
                    if (try toml.string(package.get("from"))) |value| try roots.append(scratch, try joined(storage, root, value));
                };

                if (try toml.table(poetry.get("dependencies"))) |deps| {
                    var iterator = deps.iterator();

                    while (iterator.next()) |entry| if (entry.value_ptr.* == .table) {
                        if (try toml.string(entry.value_ptr.table.get("path"))) |value| try dependencies.append(storage, .{ .alias = try r.copy(storage, entry.key_ptr.*), .root = try joined(storage, root, value) });
                    };
                }
            }

            if (try toml.table(tool.get("uv"))) |uv| {
                if (try toml.table(uv.get("workspace"))) |workspace| project.workspace_patterns = try copyStrings(storage, try toml.strings(scratch, workspace.get("members")));
                if (try toml.table(uv.get("sources"))) |deps| {
                    var iterator = deps.iterator();

                    while (iterator.next()) |entry| if (entry.value_ptr.* == .table) {
                        if (try toml.string(entry.value_ptr.table.get("path"))) |value| try dependencies.append(storage, .{ .alias = try r.copy(storage, entry.key_ptr.*), .root = try joined(storage, root, value) });
                    };
                }
            }
        }
    }

    context.project = project;

    return true;
}

fn joined(storage: std.mem.Allocator, root: []const u8, value: []const u8) ![]const u8 {
    return try r.path.rootPath(storage, root, value) orelse error.InvalidManifest;
}

fn copyStrings(storage: std.mem.Allocator, values: []const []const u8) ![]const []const u8 {
    const result = try storage.alloc([]const u8, values.len);

    for (values, result) |value, *target| target.* = try storage.dupe(u8, value);

    return result;
}

pub fn matches(name: []const u8) bool {
    return std.mem.eql(u8, name, "pyproject.toml") or std.mem.eql(u8, name, "setup.cfg") or std.mem.eql(u8, name, "setup.py");
}
