//! Literal addModule and addImport declarations in local build.zig files.
//! Dynamic build expressions and dependency.module lookups stay unresolved.

const std = @import("std");
const Index = @import("../../repo/Index.zig");
const File = @import("../../repo/File.zig");
const common = @import("../../repo/path.zig");
const Model = @import("../../project/Model.zig");
const text = @import("../../manifest/literals.zig");

pub const supported_languages: []const @import("../registry.zig").Id = &.{.zig};

pub fn discover(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, index: *const Index) ![]const Model.Project {
    var projects: std.ArrayList(Model.Project) = .empty;

    for (sources, 0..) |file, manifest| {
        if (!std.mem.eql(u8, std.fs.path.basename(file.path), "build.zig")) continue;
        const tokens = try text.lex(scratch, file.source orelse continue);
        const root = common.directory(file.path);
        const Binding = struct { variable: []const u8, target: Model.Target };
        var bindings: std.ArrayList(Binding) = .empty;
        var targets: std.ArrayList(Model.Target) = .empty;
        var dependencies: std.ArrayList(Model.Dependency) = .empty;
        const zon_path = try common.relative(scratch, root, "build.zig.zon");
        if (zon_path) |path| {
            if (index.get(path)) |id| {
                if (sources[id].source) |zon_source| {
                    const zon = try text.lex(scratch, zon_source);
                    if (structure(zon)) |body| {
                        if (text.field(body, "dependencies")) |value| {
                            if (structure(value)) |entries| {
                                var parts: text.Parts = .{ .tokens = entries };

                                while (parts.next()) |part| {
                                    if (part.len < 4 or !part[0].is(".") or !part[2].is("=")) continue;
                                    const fields = structure(part[3..]) orelse continue;
                                    const local_path = text.literal(text.field(fields, "path") orelse &.{}) orelse continue;
                                    const dependency_root = try common.rootPath(storage, root, local_path) orelse continue;
                                    try dependencies.append(storage, .{ .alias = part[1].text, .root = dependency_root });
                                }
                            }
                        }
                    }
                }
            }
        }

        for (tokens, 0..) |token, i| {
            if (!token.is("addModule") and !token.is("createModule")) continue;
            const call = text.call(tokens, i) orelse continue;
            const path = rootSource(call.arguments) orelse continue;
            const normalized = try common.relative(scratch, root, path) orelse continue;
            const id = index.get(normalized) orelse continue;
            var parts: text.Parts = .{ .tokens = call.arguments };
            const name = if (token.is("addModule")) text.literal(parts.next() orelse &.{}) orelse continue else "";
            const target: Model.Target = .{ .name = name, .kind = .library, .root = common.directory(normalized), .root_file = id, .files = try storage.dupe(File.Id, &.{id}) };
            if (name.len > 0) try targets.append(storage, target);
            // const binding = builder.addModule/createModule(...)
            if (i >= 4 and tokens[i - 3].is("=")) try bindings.append(scratch, .{ .variable = tokens[i - 4].text, .target = target });
        }

        for (tokens, 0..) |token, i| {
            if (!token.is("addImport")) continue;
            const call = text.call(tokens, i) orelse continue;
            var args: text.Parts = .{ .tokens = call.arguments };
            const alias = text.literal(args.next() orelse &.{}) orelse continue;
            const value = args.next() orelse continue;
            if (value.len != 1 or value[0].kind != .word) continue;

            for (bindings.items) |binding| {
                if (value[0].is(binding.variable)) {
                    var target = binding.target;
                    target.name = alias;
                    try targets.append(storage, target);
                }
            }
        }

        try projects.append(storage, .{ .kind = .zig, .root = root, .name = if (root.len == 0) "root" else std.fs.path.basename(root), .manifest = manifest, .targets = try targets.toOwnedSlice(storage), .dependencies = try dependencies.toOwnedSlice(storage) });
    }

    return projects.toOwnedSlice(storage);
}

fn structure(tokens: []const text.Token) ?[]const text.Token {
    const items = text.trim(tokens);
    if (items.len < 3 or !items[0].is(".") or !items[1].is("{") or text.matching(items, 1) != items.len - 1) return null;

    return items[2 .. items.len - 1];
}

fn rootSource(tokens: []const text.Token) ?[]const u8 {
    for (tokens, 0..) |token, i| {
        if (!token.is("root_source_file") or i + 2 >= tokens.len or !tokens[i + 1].is("=")) continue;
        // Accept only .root_source_file = builder.path("literal").
        if (i + 5 < tokens.len and tokens[i + 2].kind == .word and tokens[i + 3].is(".") and tokens[i + 4].is("path")) {
            const call = text.call(tokens, i + 4) orelse continue;

            return text.literal(call.arguments);
        }
    }

    return null;
}
