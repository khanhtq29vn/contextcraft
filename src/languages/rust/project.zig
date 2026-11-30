//! Cargo metadata read from parsed TOML tables. Documents are temporary.
//! Every decoded name and path retained in the model is copied into its arena.

const std = @import("std");
const Diagnostic = @import("../../Diagnostic.zig");
const Index = @import("../../repo/Index.zig");
const zlob = @import("zlob");
const File = @import("../../repo/File.zig");
const common = @import("../../repo/path.zig");
const Model = @import("../../project/Model.zig");
const toml = @import("../../manifest/toml.zig");

pub const supported_languages: []const @import("../registry.zig").Id = &.{.rust};

pub const Discovery = struct { projects: []const Model.Project, workspaces: []const Model.Workspace };
const Manifest = struct { file: File.Id, root: []const u8, document: toml.Document };
const Usage = @FieldType(Model.Dependency, "usage");

/// `storage` retains model data. `scratch` owns temporary parsed documents. No
/// model field borrows parser-owned tables, arrays, or decoded strings.
pub fn discover(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, index: *const Index, diagnostic: ?*?Diagnostic) !Discovery {
    var manifests: std.ArrayList(Manifest) = .empty;
    defer for (manifests.items) |manifest| manifest.document.deinit();

    for (sources, 0..) |file, id| {
        if (!std.mem.eql(u8, std.fs.path.basename(file.path), "Cargo.toml")) continue;
        const source = file.source orelse continue;
        var position: ?Diagnostic.Position = null;
        const document = toml.parsePosition(scratch, source, &position) catch |err| {
            Diagnostic.set(diagnostic, id, .manifest);
            if (diagnostic) |output| output.*.?.position = position;

            return err;
        };

        errdefer document.deinit();
        try manifests.append(scratch, .{ .file = id, .root = common.directory(file.path), .document = document });
    }

    var projects: std.ArrayList(Model.Project) = .empty;

    for (manifests.items) |manifest| {
        errdefer Diagnostic.set(diagnostic, manifest.file, .manifest);
        const root_table = &manifest.document.value;
        const package = try toml.table(root_table.get("package")) orelse continue;
        const name = try toml.string(package.get("name")) orelse return error.InvalidManifest;
        var targets: std.ArrayList(Model.Target) = .empty;
        try discoverTargets(storage, sources, index, manifest, package, name, &targets);

        var dependencies: std.ArrayList(Model.Dependency) = .empty;
        try discoverDependencies(storage, manifests.items, manifest, root_table, &dependencies);
        if (try toml.table(root_table.get("target"))) |target_tables| {
            var iterator = target_tables.iterator();

            while (iterator.next()) |entry| {
                const target = try toml.table(entry.value_ptr.*) orelse return error.InvalidManifest;
                try discoverDependencies(storage, manifests.items, manifest, target, &dependencies);
            }
        }

        try projects.append(storage, .{
            .kind = .cargo,
            .root = manifest.root,
            .name = try crateName(storage, name),
            .manifest = manifest.file,
            .targets = try targets.toOwnedSlice(storage),
            .dependencies = try dependencies.toOwnedSlice(storage),
        });
    }

    var workspaces: std.ArrayList(Model.Workspace) = .empty;

    for (manifests.items) |manifest| {
        const workspace = try toml.table(manifest.document.value.get("workspace")) orelse continue;
        const patterns = try toml.strings(scratch, workspace.get("members"));
        const exclusions = try toml.strings(scratch, workspace.get("exclude"));
        var members: std.ArrayList(usize) = .empty;

        for (projects.items, 0..) |project, id| {
            if (!common.contains(manifest.root, project.root)) continue;
            const root_member = std.mem.eql(u8, manifest.root, project.root);
            const relative = if (root_member) "." else project.root[if (manifest.root.len == 0) 0 else manifest.root.len + 1..];
            var include = root_member;

            for (patterns) |pattern| include = include or try matches(scratch, pattern, relative);

            for (exclusions) |pattern| {
                if (try matches(scratch, pattern, relative)) include = false;
            }

            if (include) try members.append(storage, id);
        }

        try workspaces.append(storage, .{ .root = manifest.root, .members = try members.toOwnedSlice(storage) });
    }

    return .{ .projects = try projects.toOwnedSlice(storage), .workspaces = try workspaces.toOwnedSlice(storage) };
}

fn discoverTargets(storage: std.mem.Allocator, sources: []const File, index: *const Index, manifest: Manifest, package: *const toml.Table, name: []const u8, targets: *std.ArrayList(Model.Target)) !void {
    const root_table = &manifest.document.value;
    const library = try toml.table(root_table.get("lib"));
    if (library != null or try toml.boolean(package.get("autolib"), true)) {
        const path = if (library) |lib| try toml.string(lib.get("path")) orelse "src/lib.rs" else "src/lib.rs";
        const target_name = if (library) |lib| try toml.string(lib.get("name")) orelse name else name;
        try addTarget(storage, index, targets, manifest.root, path, target_name, .library);
    }

    if (try toml.boolean(package.get("autobins"), true)) try addTarget(storage, index, targets, manifest.root, "src/main.rs", name, .executable);

    for ([_][]const u8{ "bin", "test", "bench", "example" }) |category| {
        for (try toml.array(root_table.get(category))) |value| {
            const target = try toml.table(value) orelse return error.InvalidManifest;
            const path = try toml.string(target.get("path")) orelse continue;
            const target_name = try toml.string(target.get("name")) orelse name;
            try addTarget(storage, index, targets, manifest.root, path, target_name, if (std.mem.eql(u8, category, "bin")) .executable else .test_target);
        }
    }

    // Conventional src/bin, examples, tests, and benches entry points.
    for (sources) |candidate| {
        if (candidate.language != .rust or !common.contains(manifest.root, candidate.path)) continue;
        const relative = candidate.path[if (manifest.root.len == 0) 0 else manifest.root.len + 1..];
        const is_bin = std.mem.startsWith(u8, relative, "src/bin/");
        const category: []const u8 = if (is_bin) "autobins" else if (std.mem.startsWith(u8, relative, "tests/")) "autotests" else if (std.mem.startsWith(u8, relative, "examples/")) "autoexamples" else if (std.mem.startsWith(u8, relative, "benches/")) "autobenches" else continue;
        if (!try toml.boolean(package.get(category), true)) continue;
        const subpath = relative[if (is_bin) 8 else (std.mem.indexOfScalar(u8, relative, '/').? + 1)..];
        const slash = std.mem.indexOfScalar(u8, subpath, '/');
        if (slash != null and !std.mem.eql(u8, subpath[slash.? + 1 ..], "main.rs")) continue;
        const target_name = if (slash) |position| subpath[0..position] else std.fs.path.stem(subpath);
        try addTarget(storage, index, targets, manifest.root, relative, target_name, if (is_bin) .executable else .test_target);
    }

    const build = package.get("build");
    if (build) |value| {
        switch (value) {
            .boolean => |enabled| if (enabled) {
                try addTarget(storage, index, targets, manifest.root, "build.rs", "build", .build);
            },
            .string => |path| try addTarget(storage, index, targets, manifest.root, path, "build", .build),
            else => return error.InvalidManifest,
        }
    } else try addTarget(storage, index, targets, manifest.root, "build.rs", "build", .build);
}

fn discoverDependencies(storage: std.mem.Allocator, manifests: []const Manifest, manifest: Manifest, table: *const toml.Table, dependencies: *std.ArrayList(Model.Dependency)) !void {
    for ([_][]const u8{ "dependencies", "dev-dependencies", "build-dependencies" }, [_]Usage{ .normal, .development, .build }) |key, usage| {
        const entries = try toml.table(table.get(key)) orelse continue;
        var iterator = entries.iterator();

        while (iterator.next()) |entry| {
            if (entry.value_ptr.* == .string) continue; // Registry version requirement.
            const dependency = try toml.table(entry.value_ptr.*) orelse return error.InvalidManifest;
            var base = manifest.root;
            var path = try toml.string(dependency.get("path"));
            if (path == null and try toml.boolean(dependency.get("workspace"), false)) {
                const workspace_manifest = try workspaceFor(manifests, manifest) orelse return error.InvalidManifest;
                const workspace = (try toml.table(workspace_manifest.document.value.get("workspace"))).?;
                const workspace_dependencies = try toml.table(workspace.get("dependencies")) orelse return error.InvalidManifest;
                const inherited = workspace_dependencies.get(entry.key_ptr.*) orelse return error.InvalidManifest;
                if (inherited == .string) continue;
                const inherited_table = try toml.table(inherited) orelse return error.InvalidManifest;
                path = try toml.string(inherited_table.get("path"));
                base = workspace_manifest.root;
            }

            const local_path = path orelse continue;
            const root = try common.rootPath(storage, base, local_path) orelse continue;
            try dependencies.append(storage, .{ .alias = try crateName(storage, entry.key_ptr.*), .root = root, .usage = usage });
        }
    }
}

fn workspaceFor(manifests: []const Manifest, manifest: Manifest) !?Manifest {
    var nearest: ?Manifest = null;

    for (manifests) |candidate| {
        if (!common.contains(candidate.root, manifest.root)) continue;
        if (try toml.table(candidate.document.value.get("workspace")) == null) continue;
        if (nearest == null or nearest.?.root.len < candidate.root.len) nearest = candidate;
    }

    return nearest;
}

fn addTarget(storage: std.mem.Allocator, index: *const Index, targets: *std.ArrayList(Model.Target), root: []const u8, path: []const u8, name: []const u8, kind: Model.TargetKind) !void {
    const absolute = try common.relative(storage, root, path) orelse return;
    const id = index.get(absolute) orelse return;

    for (targets.items) |target| {
        if (target.root_file == id) return;
    }

    try targets.append(storage, .{ .name = try crateName(storage, name), .kind = kind, .root = common.directory(absolute), .root_file = id, .files = try storage.dupe(File.Id, &.{id}) });
}

fn crateName(storage: std.mem.Allocator, name: []const u8) ![]const u8 {
    const result = try storage.dupe(u8, name);
    std.mem.replaceScalar(u8, result, '-', '_');

    return result;
}

fn matches(allocator: std.mem.Allocator, pattern: []const u8, path: []const u8) !bool {
    const indices = try zlob.matchPathIndices(allocator, pattern, &.{path}, .{ .doublestar_recursive = true });

    return indices.len > 0;
}
