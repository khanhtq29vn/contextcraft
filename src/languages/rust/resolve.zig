//! Cargo target/module graphs and static use-tree resolution. No rustc execution,
//! macro expansion, or cfg evaluation: edges represent possible local references.

const std = @import("std");
const Index = @import("../../repo/Index.zig");
const Graph = @import("../../graph/Graph.zig");
const File = @import("../../repo/File.zig");
const Model = @import("../../project/Model.zig");
const common = @import("../../repo/path.zig");
const text = @import("../../manifest/literals.zig");
const Resolution = @import("../../resolve/relative.zig").Resolution;

const Module = struct { project: usize, target: usize, key: []const u8, file: File.Id, directory: []const u8, walk: bool, test_only: bool = false };
const Endpoint = struct { module: usize, file: File.Id };
const Alias = struct { module: usize, name: []const u8, endpoint: Endpoint, ambiguous: bool = false };
const Import = struct { path: []const u8, alias: ?[]const u8 = null, glob: bool = false };

pub fn resolve(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, index: *const Index, model: Model, edges: *std.ArrayList(Graph.Edge), resolutions: []Resolution, reference_offsets: []const usize) !void {
    var modules: std.ArrayList(Module) = .empty;

    for (model.projects, 0..) |project, project_id| {
        if (project.kind != .cargo) continue;

        for (project.targets, 0..) |target, target_id| {
            if (target.root_file) |file| try modules.append(scratch, .{ .project = project_id, .target = target_id, .key = "", .file = file, .directory = common.directory(sources[file].path), .walk = true });
        }
    }

    var i: usize = 0;

    while (i < modules.items.len) : (i += 1) {
        const parent = modules.items[i];
        if (!parent.walk) continue;

        for (sources[parent.file].references, 0..) |reference, reference_index| {
            const declaration = switch (reference) {
                .rust_module => |value| value,
                else => continue,
            };

            if (declaration.unsupported_path) continue;
            const context = try std.mem.join(scratch, "::", declaration.context);
            const namespace = try joinKey(scratch, parent.key, context);
            const key = try joinKey(scratch, namespace, rawName(declaration.name));
            if (findModule(modules.items, parent, key) != null) continue;
            const context_path = try std.mem.join(scratch, "/", declaration.context);
            const base = if (context_path.len == 0) parent.directory else try std.fmt.allocPrint(scratch, "{s}/{s}", .{ parent.directory, context_path });
            var target_file = parent.file;
            var directory: []const u8 = try std.fmt.allocPrint(scratch, "{s}/{s}", .{ base, rawName(declaration.name) });
            if (!declaration.inline_body) {
                if (declaration.path_override) |override| {
                    const override_base = if (declaration.context.len == 0) common.directory(sources[parent.file].path) else base;
                    const path = try common.relative(scratch, override_base, override) orelse continue;
                    target_file = index.get(path) orelse continue;
                } else {
                    const flat = try common.relative(scratch, base, try std.fmt.allocPrint(scratch, "{s}.rs", .{rawName(declaration.name)})) orelse continue;
                    const nested = try common.relative(scratch, base, try std.fmt.allocPrint(scratch, "{s}/mod.rs", .{rawName(declaration.name)})) orelse continue;
                    const a = index.get(flat);
                    const b = index.get(nested);
                    if ((a == null) == (b == null)) continue;
                    target_file = a orelse b.?;
                }

                if (sources[target_file].language != .rust or model.owners[target_file] != parent.project) continue;
                var cycle = false;

                for (modules.items) |ancestor| {
                    if (ancestor.project == parent.project and ancestor.target == parent.target and ancestor.file == target_file and
                        (ancestor.key.len == 0 or std.mem.eql(u8, namespace, ancestor.key) or
                            (std.mem.startsWith(u8, namespace, ancestor.key) and std.mem.startsWith(u8, namespace[ancestor.key.len..], "::")))) cycle = true;
                }

                if (cycle) continue;
                const path = sources[target_file].path;
                directory = if (std.mem.eql(u8, std.fs.path.basename(path), "mod.rs")) common.directory(path) else path[0 .. path.len - 3];
                try edges.append(scratch, .{ .importer = parent.file, .dependency = target_file });
            }

            record(resolutions, reference_offsets, parent.file, reference_index, target_file);
            try modules.append(scratch, .{ .project = parent.project, .target = parent.target, .key = key, .file = target_file, .directory = directory, .walk = !declaration.inline_body, .test_only = parent.test_only or declaration.test_only });
        }
    }

    // Use trees depend only on the source reference, not on the alias pass.
    // Cache their expansion in scratch storage instead of lexing each pass.
    const expanded = try scratch.alloc(?[]const Import, resolutions.len);
    @memset(expanded, null);
    var aliases: std.ArrayList(Alias) = .empty;
    // Each successful pass adds a previously unseen alias, so this is bounded by
    // the finite set of imports. Ambiguous aliases never select arbitrary files.
    var changed = true;
    var pass: usize = 0;
    var alias_limit: usize = 0;

    for (modules.items) |module| {
        if (module.walk) {
            alias_limit += sources[module.file].references.len;
        }
    }

    while (changed and pass <= alias_limit) : (pass += 1) {
        changed = false;

        for (modules.items, 0..) |module, module_id| {
            if (!module.walk) continue;

            for (sources[module.file].references, 0..) |reference, reference_index| {
                const imported = switch (reference) {
                    .rust_use => |value| value,
                    else => continue,
                };

                const context = try std.mem.join(scratch, "::", imported.context);
                const key = try joinKey(scratch, module.key, context);
                const scope = findModule(modules.items, module, key) orelse module_id;
                const cached = &expanded[reference_offsets[module.file] + reference_index];
                if (cached.* == null) {
                    var imports: std.ArrayList(Import) = .empty;
                    try expand(scratch, try text.lex(scratch, imported.name), "", 0, &imports);
                    cached.* = imports.items;
                }

                for (cached.*.?) |item| {
                    const endpoint = try resolveImport(scratch, modules.items, aliases.items, model, scope, item.path, imported.test_only) orelse continue;
                    record(resolutions, reference_offsets, module.file, reference_index, endpoint.file);
                    if (endpoint.file != module.file) try edges.append(scratch, .{ .importer = module.file, .dependency = endpoint.file });
                    const name = item.alias orelse lastComponent(item.path);
                    if (!item.glob and !std.mem.eql(u8, name, "_")) {
                        var exists = false;

                        for (aliases.items) |*alias| {
                            if (alias.module == scope and std.mem.eql(u8, alias.name, name)) {
                                exists = true;
                                if (alias.endpoint.file != endpoint.file or alias.endpoint.module != endpoint.module) alias.ambiguous = true;
                            }
                        }

                        if (!exists) {
                            try aliases.append(scratch, .{ .module = scope, .name = name, .endpoint = endpoint });
                            changed = true;
                        }
                    }
                }
            }
        }
    }

    for (model.projects, 0..) |project, project_id| {
        if (project.kind != .cargo) continue;

        for (project.targets, 0..) |*target, target_id| {
            var members: std.ArrayList(File.Id) = .empty;

            for (modules.items) |module| {
                if (module.project == project_id and module.target == target_id and std.mem.indexOfScalar(File.Id, members.items, module.file) == null) try members.append(scratch, module.file);
            }

            target.files = try storage.dupe(File.Id, members.items);
        }
    }
}

fn resolveImport(allocator: std.mem.Allocator, modules: []const Module, aliases: []const Alias, model: Model, scope: usize, raw_path: []const u8, test_only: bool) !?Endpoint {
    const path = std.mem.trimStart(u8, raw_path, ":");
    const current = modules[scope];
    var parts = std.mem.splitSequence(u8, path, "::");
    const first = parts.next() orelse return null;
    var base = current;
    var key: []const u8 = "";
    var remainder = path;
    var allow_root = false;
    if (std.mem.eql(u8, first, "crate")) {
        allow_root = true;
        remainder = if (path.len > 5) path[7..] else "";
    } else if (std.mem.eql(u8, first, "self")) {
        allow_root = true;
        key = current.key;
        remainder = if (path.len > 4) path[6..] else "";
    } else if (std.mem.eql(u8, first, "super")) {
        allow_root = true;
        key = current.key;

        while (std.mem.eql(u8, remainder, "super") or std.mem.startsWith(u8, remainder, "super::")) {
            if (key.len == 0) return null;
            key = parentKey(key);
            remainder = if (remainder.len > 5) remainder[7..] else "";
        }
    } else {
        for (aliases) |alias| {
            if (alias.module == scope and std.mem.eql(u8, alias.name, first)) {
                if (alias.ambiguous) return null;
                if (path.len == first.len) return alias.endpoint;
                base = modules[alias.endpoint.module];
                const suffix = path[first.len + 2 ..];
                const aliased = try joinKey(allocator, base.key, suffix);
                var candidate = aliased;

                while (true) {
                    if (findModule(modules, base, candidate)) |id| return .{ .module = id, .file = modules[id].file };
                    if (std.mem.eql(u8, candidate, base.key) or candidate.len == 0) break;
                    candidate = parentKey(candidate);
                }

                return alias.endpoint;
            }
        }

        var local_project: ?usize = null;
        const owner = model.projects[current.project];
        if (owner.targets[current.target].kind != .build and std.mem.eql(u8, owner.name, first)) local_project = current.project;

        for (owner.dependencies) |dependency| {
            if (!std.mem.eql(u8, dependency.alias, first)) continue;
            const kind = owner.targets[current.target].kind;
            if (dependency.usage == .build and kind != .build) continue;
            if (dependency.usage != .build and kind == .build) continue;
            if (dependency.usage == .development and kind != .test_target and !current.test_only and !test_only) continue;

            for (model.projects, 0..) |project, id| {
                if (project.kind == .cargo and std.mem.eql(u8, project.root, dependency.root)) local_project = id;
            }
        }

        if (local_project) |project| {
            allow_root = true;
            var found = false;

            for (modules) |module| {
                if (module.project == project and module.key.len == 0 and model.projects[project].targets[module.target].kind == .library) {
                    base = module;
                    found = true;
                    break;
                }
            }

            if (!found) return null;
            remainder = if (path.len > first.len) path[first.len + 2 ..] else "";
        } else {
            // Resolve only an actual module in lexical scope or at crate root.
            // An unknown external crate must not fall back to the current file.
            const local = try joinKey(allocator, current.key, first);
            if (findModule(modules, current, local) != null) {
                key = current.key;
            } else if (findModule(modules, current, first) == null) return null;
        }
    }

    const combined = try joinKey(allocator, key, remainder);
    var candidate = combined;

    while (true) {
        if (candidate.len == 0 and !allow_root) break;
        if (findModule(modules, base, candidate)) |id| return .{ .module = id, .file = modules[id].file };
        if (candidate.len == 0) break;
        candidate = parentKey(candidate);
    }

    return null;
}

fn expand(allocator: std.mem.Allocator, tokens: []const text.Token, prefix: []const u8, depth: usize, output: *std.ArrayList(Import)) !void {
    if (depth > 64 or tokens.len == 0) return;
    var path: std.ArrayList(u8) = .empty;
    try path.appendSlice(allocator, prefix);
    var alias: ?[]const u8 = null;
    var glob = false;
    var i: usize = 0;

    while (i < tokens.len) : (i += 1) {
        const token = tokens[i];
        if (token.is("{")) {
            const end = text.matching(tokens, i) orelse return;
            var parts: text.Parts = .{ .tokens = tokens[i + 1 .. end] };

            while (parts.next()) |part| try expand(allocator, part, path.items, depth + 1, output);
            return;
        }

        if (token.is("as")) {
            if (i + 1 < tokens.len) alias = tokens[i + 1].text;
            break;
        }

        if (token.is("*")) {
            glob = true;
            break;
        }

        if (token.is("\n") or token.is("#") or (token.is("r") and i + 1 < tokens.len and tokens[i + 1].is("#"))) continue;
        try path.appendSlice(allocator, token.text);
    }

    var result: []const u8 = path.items;

    while (std.mem.endsWith(u8, result, "::")) result = result[0 .. result.len - 2];
    if (std.mem.endsWith(u8, result, "::self")) result = result[0 .. result.len - 6];
    if (result.len > 0) try output.append(allocator, .{ .path = result, .alias = alias, .glob = glob });
}

fn findModule(modules: []const Module, scope: Module, key: []const u8) ?usize {
    for (modules, 0..) |module, id| {
        if (module.project == scope.project and module.target == scope.target and std.mem.eql(u8, module.key, key)) return id;
    }

    return null;
}

fn joinKey(allocator: std.mem.Allocator, a: []const u8, b: []const u8) ![]const u8 {
    if (a.len == 0) return b;
    if (b.len == 0) return a;

    return std.fmt.allocPrint(allocator, "{s}::{s}", .{ a, b });
}

fn parentKey(key: []const u8) []const u8 {
    return if (std.mem.lastIndexOf(u8, key, "::")) |i| key[0..i] else "";
}

fn lastComponent(key: []const u8) []const u8 {
    return if (std.mem.lastIndexOf(u8, key, "::")) |i| key[i + 2 ..] else key;
}

fn rawName(name: []const u8) []const u8 {
    return if (std.mem.startsWith(u8, name, "r#")) name[2..] else name;
}

fn record(resolutions: []Resolution, offsets: []const usize, file: File.Id, reference_index: usize, target: File.Id) void {
    resolutions[offsets[file] + reference_index].outcome = .{ .resolved = target };
}
