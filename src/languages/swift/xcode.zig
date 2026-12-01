//! Static Xcode source membership, target dependencies, and workspace references.
//! No build settings, commands, or paths outside the repository are evaluated.
const std = @import("std");
const File = @import("../../repo/File.zig");
const Index = @import("../../repo/Index.zig");
const Model = @import("../../project/Model.zig");
const path = @import("../../repo/path.zig");
const xml = @import("../../manifest/xml.zig");
const Plist = @import("Plist.zig");
const Value = Plist.Value;
const Object = std.json.ObjectMap;
const Paths = std.StringHashMapUnmanaged([]const u8);

fn field(value: Value, name: []const u8) ?Value {
    return if (value == .object) value.object.get(name) else null;
}

fn string(value: Value, name: []const u8) ?[]const u8 {
    const child = field(value, name) orelse return null;
    return if (child == .string) child.string else null;
}

fn array(value: Value, name: []const u8) []const Value {
    const child = field(value, name) orelse return &.{};
    return if (child == .array) child.array.items else &.{};
}

fn text(value: Value) ?[]const u8 {
    return if (value == .string) value.string else null;
}

fn is(value: Value, kind: []const u8) bool {
    return std.mem.eql(u8, string(value, "isa") orelse "", kind);
}

fn local(scratch: std.mem.Allocator, base: []const u8, name: []const u8) !?[]const u8 {
    if (std.mem.indexOfScalar(u8, name, '$') != null) return null;
    return path.rootPath(scratch, base, if (name.len == 0) "." else name);
}

pub fn discover(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, index: *const Index) ![]const Model.Project {
    var projects: std.ArrayList(Model.Project) = .empty;
    for (sources, 0..) |file, id| {
        if (!std.mem.eql(u8, std.fs.path.basename(file.path), "project.pbxproj") or !std.mem.endsWith(u8, path.directory(file.path), ".xcodeproj")) continue;
        const source = file.source orelse continue;
        const document = try Plist.parse(scratch, source);
        const objects_value = field(document, "objects") orelse return error.InvalidManifest;
        if (objects_value != .object) return error.InvalidManifest;
        const objects = objects_value.object;
        const root = path.directory(path.directory(file.path));
        var paths: Paths = .empty;
        for (objects.values()) |object| {
            if (is(object, "PBXProject")) if (string(object, "mainGroup")) |group| try groupPaths(scratch, objects, group, root, &paths);
        }
        var targets: std.ArrayList(Model.Target) = .empty;
        for (objects.keys(), objects.values()) |target_id, object| {
            if (!is(object, "PBXNativeTarget")) continue;
            const name = try moduleName(scratch, objects, object) orelse continue;
            var members: std.ArrayList(File.Id) = .empty;
            for (array(object, "buildPhases")) |phase_id| {
                const phase = objects.get(text(phase_id) orelse continue) orelse continue;
                if (!is(phase, "PBXSourcesBuildPhase")) continue;
                for (array(phase, "files")) |build_id| {
                    const build = objects.get(text(build_id) orelse continue) orelse continue;
                    const filename = paths.get(string(build, "fileRef") orelse continue) orelse continue;
                    const member = index.get(filename) orelse continue;
                    if (sources[member].language == .swift) try members.append(scratch, member);
                }
            }
            for (array(object, "fileSystemSynchronizedGroups")) |group_id| {
                const key = text(group_id) orelse continue;
                const group = objects.get(key) orelse continue;
                const directory = paths.get(key) orelse (try local(scratch, root, string(group, "path") orelse continue) orelse continue);
                var excluded: std.ArrayList([]const u8) = .empty;
                for (array(group, "exceptions")) |exception_id| {
                    const exception = objects.get(text(exception_id) orelse continue) orelse continue;
                    if (!std.mem.eql(u8, string(exception, "target") orelse "", target_id)) continue;
                    for (array(exception, "membershipExceptions")) |entry| {
                        const normalized = try local(scratch, directory, text(entry) orelse continue) orelse continue;
                        try excluded.append(scratch, normalized);
                    }
                }
                for (sources, 0..) |candidate, member| {
                    if (candidate.language != .swift or !path.contains(directory, candidate.path)) continue;
                    var omit = false;
                    for (excluded.items) |entry| omit = omit or path.contains(entry, candidate.path);
                    if (!omit) try members.append(scratch, member);
                }
            }
            std.mem.sort(File.Id, members.items, {}, std.sort.asc(File.Id));
            var count: usize = 0;
            for (members.items) |member| {
                if (count != 0 and members.items[count - 1] == member) continue;
                members.items[count] = member;
                count += 1;
            }
            var dependencies: std.ArrayList(Model.TargetDependency) = .empty;
            for (array(object, "dependencies")) |dependency_id| {
                const dependency = objects.get(text(dependency_id) orelse continue) orelse continue;
                if (string(dependency, "target")) |target| {
                    try dependencies.append(storage, .{ .name = try storage.dupe(u8, target) });
                } else if (string(dependency, "targetProxy")) |proxy_id| {
                    const proxy = objects.get(proxy_id) orelse continue;
                    const portal = paths.get(string(proxy, "containerPortal") orelse continue) orelse continue;
                    const target = string(proxy, "remoteGlobalIDString") orelse continue;
                    const manifest = try std.fmt.allocPrint(storage, "{s}/project.pbxproj", .{portal});
                    try dependencies.append(storage, .{ .name = try storage.dupe(u8, target), .package = manifest });
                }
            }
            try targets.append(storage, .{
                .id = try storage.dupe(u8, target_id),
                .name = try storage.dupe(u8, name),
                .root = root,
                .kind = .library,
                .files = try storage.dupe(File.Id, members.items[0..count]),
                .dependencies = try dependencies.toOwnedSlice(storage),
            });
        }
        try projects.append(storage, .{ .kind = .swift, .root = root, .manifest = id, .name = std.fs.path.stem(path.directory(file.path)), .targets = try targets.toOwnedSlice(storage) });
    }
    return projects.toOwnedSlice(storage);
}

fn groupPaths(scratch: std.mem.Allocator, objects: Object, first: []const u8, root: []const u8, paths: *Paths) !void {
    const Pending = struct { id: []const u8, parent: []const u8 };
    var pending: std.ArrayList(Pending) = .empty;
    var seen: std.StringHashMapUnmanaged(void) = .empty;
    try pending.append(scratch, .{ .id = first, .parent = root });
    while (pending.pop()) |item| {
        const entry = try seen.getOrPut(scratch, item.id);
        if (entry.found_existing) continue;
        const object = objects.get(item.id) orelse continue;
        const tree = string(object, "sourceTree") orelse "<group>";
        const base = if (std.mem.eql(u8, tree, "<group>")) item.parent else if (std.mem.eql(u8, tree, "SOURCE_ROOT")) root else continue;
        const location = try local(scratch, base, string(object, "path") orelse "") orelse continue;
        try paths.put(scratch, item.id, location);
        for (array(object, "children")) |child| {
            try pending.append(scratch, .{ .id = text(child) orelse continue, .parent = location });
        }
    }
}

fn moduleName(scratch: std.mem.Allocator, objects: Object, target: Value) !?[]const u8 {
    var name: ?[]const u8 = null;
    if (objects.get(string(target, "buildConfigurationList") orelse "")) |list| {
        for (array(list, "buildConfigurations")) |configuration_id| {
            const configuration = objects.get(text(configuration_id) orelse continue) orelse continue;
            const settings = field(configuration, "buildSettings") orelse continue;
            const value = string(settings, "PRODUCT_MODULE_NAME") orelse continue;
            if (std.mem.indexOfScalar(u8, value, '$') != null) continue;
            if (name) |existing| {
                if (!std.mem.eql(u8, existing, value)) return null;
            }
            name = value;
        }
    }
    if (name) |value| return value;
    const fallback = string(target, "productName") orelse string(target, "name") orelse return null;
    if (fallback.len == 0 or std.mem.indexOfScalar(u8, fallback, '$') != null) return null;
    const normalized = try scratch.dupe(u8, fallback);
    std.mem.replaceScalar(u8, normalized, '-', '_');
    return normalized;
}

pub fn workspaces(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, projects: []const Model.Project) ![]const Model.Workspace {
    var result: std.ArrayList(Model.Workspace) = .empty;
    for (sources) |file| {
        if (!std.mem.eql(u8, std.fs.path.basename(file.path), "contents.xcworkspacedata")) continue;
        const source = file.source orelse continue;
        const root = path.directory(path.directory(file.path));
        var parents: std.ArrayList(?[]const u8) = .empty;
        var current: ?[]const u8 = root;
        var tags: xml.Tags = .{ .source = source };
        var members: std.ArrayList(usize) = .empty;
        while (tags.next()) |tag| {
            if (tag.closing) {
                current = parents.pop() orelse return error.InvalidManifest;
                continue;
            }
            var location = current;
            if (tag.attribute("location")) |raw| {
                location = if (std.mem.startsWith(u8, raw, "group:"))
                    if (current) |base| try local(scratch, base, raw[6..]) else null
                else if (std.mem.startsWith(u8, raw, "container:"))
                    try local(scratch, root, raw[10..])
                else
                    null;
            }
            if (std.mem.eql(u8, tag.name, "FileRef")) if (location) |directory| {
                const manifest = try std.fmt.allocPrint(scratch, "{s}/project.pbxproj", .{directory});
                for (projects, 0..) |project, id| {
                    if (project.kind != .swift or !std.mem.eql(u8, sources[project.manifest].path, manifest)) continue;
                    if (std.mem.indexOfScalar(usize, members.items, id) == null) try members.append(storage, id);
                }
            };
            if (!tag.empty) {
                if (parents.items.len >= 64) return error.InvalidManifest;
                try parents.append(scratch, current);
                current = location;
            }
        }
        if (parents.items.len != 0) return error.InvalidManifest;
        try result.append(storage, .{ .root = root, .members = try members.toOwnedSlice(storage) });
    }
    return result.toOwnedSlice(storage);
}
