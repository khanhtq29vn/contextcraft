//! Literal Pub package metadata, path dependencies, and workspace membership.

const std = @import("std");
const Context = @import("../../project/DiscoveryContext.zig");
const r = @import("../../project/metadata.zig");
const yaml = @import("../../manifest/yaml.zig");

pub const supported_languages: []const @import("../registry.zig").Id = &.{.dart};

pub fn matches(name: []const u8) bool {
    return std.mem.eql(u8, name, "pubspec.yaml");
}

pub fn read(c: *Context, source: []const u8, _: []const u8) !bool {
    const value = try yaml.parse(c.scratch, source);
    c.project.name = try r.copy(c.storage, r.string(r.get(value, "name")) orelse c.project.name);
    c.project.workspace_patterns = try r.strings(c.storage, r.get(value, "workspace"));
    try c.roots.append(c.scratch, try r.path.rootPath(c.storage, c.project.root, "lib") orelse return error.InvalidManifest);

    for ([_][]const u8{ "dependencies", "dev_dependencies", "dependency_overrides" }) |key| {
        const deps = r.get(value, key) orelse continue;
        if (deps != .object) continue;
        var iterator = deps.object.iterator();

        while (iterator.next()) |item| {
            const local = r.string(r.get(item.value_ptr.*, "path"));
            const local_root = if (local) |path| try r.path.rootPath(c.storage, c.project.root, path) else null;
            if (local != null and local_root == null) c.project.incomplete = true;
            const dependency: @import("../../project/Model.zig").Dependency = .{
                .alias = try r.copy(c.storage, item.key_ptr.*),
                .local = local_root != null,
                .root = local_root orelse "",
                .usage = if (std.mem.eql(u8, key, "dev_dependencies")) .development else .normal,
            };
            var replaced = false;

            for (c.dependencies.items) |*existing| {
                if (std.mem.eql(u8, existing.alias, dependency.alias)) {
                    existing.* = dependency;
                    replaced = true;
                    break;
                }
            }

            if (!replaced) try c.dependencies.append(c.storage, dependency);
        }
    }

    return true;
}
