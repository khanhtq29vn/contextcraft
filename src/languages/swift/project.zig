//! Literal SwiftPM target/product metadata. Package.swift is never executed.

const std = @import("std");
const File = @import("../../repo/File.zig");
const common = @import("../../repo/path.zig");
const Model = @import("../../project/Model.zig");
const text = @import("../../manifest/literals.zig");

pub const supported_languages: []const @import("../registry.zig").Id = &.{.swift};

pub fn discover(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, index: *const @import("../../repo/Index.zig")) ![]const Model.Project {
    var projects: std.ArrayList(Model.Project) = .empty;

    for (sources, 0..) |file, manifest| {
        if (!std.mem.eql(u8, std.fs.path.basename(file.path), "Package.swift")) continue;
        const source = file.source orelse continue;
        const tokens = try text.lex(scratch, source);
        const root = common.directory(file.path);

        for (tokens, 0..) |token, i| {
            if (!token.is("Package") or i < 2 or !tokens[i - 1].is("=") or !tokens[i - 2].is("package")) continue;
            const package = text.call(tokens, i) orelse continue;
            const name = text.literal(text.field(package.arguments, "name") orelse &.{}) orelse continue;
            var dependencies: std.ArrayList(Model.Dependency) = .empty;
            if (text.field(package.arguments, "dependencies")) |value| {
                var parts: text.Parts = .{ .tokens = text.array(value) orelse &.{} };

                while (parts.next()) |part| {
                    const call = memberCall(part) orelse continue;
                    if (!std.mem.eql(u8, call.name, "package")) continue;
                    const path = text.literal(text.field(call.arguments, "path") orelse &.{}) orelse continue;
                    const dependency_root = try common.rootPath(storage, root, path) orelse continue;
                    const alias = text.literal(text.field(call.arguments, "name") orelse &.{}) orelse std.fs.path.basename(path);
                    try dependencies.append(storage, .{ .alias = alias, .root = dependency_root });
                }
            }

            var products: std.ArrayList(Model.Product) = .empty;
            if (text.field(package.arguments, "products")) |value| {
                var parts: text.Parts = .{ .tokens = text.array(value) orelse &.{} };

                while (parts.next()) |part| {
                    const call = memberCall(part) orelse continue;
                    const product_name = text.literal(text.field(call.arguments, "name") orelse &.{}) orelse continue;
                    const members = try text.strings(storage, text.field(call.arguments, "targets") orelse &.{});
                    try products.append(storage, .{ .name = product_name, .targets = members });
                }
            }

            var targets: std.ArrayList(Model.Target) = .empty;
            if (text.field(package.arguments, "targets")) |value| {
                var parts: text.Parts = .{ .tokens = text.array(value) orelse &.{} };

                while (parts.next()) |part| {
                    const call = memberCall(part) orelse continue;
                    const kind: Model.TargetKind = if (std.mem.eql(u8, call.name, "target")) .library else if (std.mem.eql(u8, call.name, "executableTarget")) .executable else if (std.mem.eql(u8, call.name, "testTarget")) .test_target else continue;
                    const target_name = text.literal(text.field(call.arguments, "name") orelse &.{}) orelse continue;
                    const path = if (text.field(call.arguments, "path")) |path| text.literal(path) orelse continue else try std.fmt.allocPrint(scratch, "{s}/{s}", .{ if (kind == .test_target) "Tests" else "Sources", target_name });
                    const target_root = try common.rootPath(storage, root, path) orelse continue;
                    const excluded = try text.strings(scratch, text.field(call.arguments, "exclude") orelse &.{});
                    const source_list = text.field(call.arguments, "sources");
                    const selected = if (source_list) |list| try text.strings(scratch, list) else &.{};
                    var members: std.ArrayList(File.Id) = .empty;

                    for (sources, 0..) |candidate, id| {
                        if (candidate.language != .swift or !common.contains(target_root, candidate.path)) continue;
                        if (std.mem.eql(u8, std.fs.path.basename(candidate.path), "Package.swift")) continue;
                        var nested_package = false;

                        for (sources) |boundary| {
                            if (!std.mem.eql(u8, std.fs.path.basename(boundary.path), "Package.swift")) continue;
                            const nested_root = common.directory(boundary.path);
                            if (!std.mem.eql(u8, nested_root, root) and common.contains(root, nested_root) and common.contains(nested_root, candidate.path)) nested_package = true;
                        }

                        if (nested_package) continue;
                        var include = source_list == null;

                        for (selected) |selection| {
                            const selected_root = try common.rootPath(scratch, target_root, selection) orelse continue;
                            include = include or common.contains(selected_root, candidate.path);
                        }

                        for (excluded) |exclusion| {
                            const excluded_root = try common.rootPath(scratch, target_root, exclusion) orelse continue;
                            if (common.contains(excluded_root, candidate.path)) include = false;
                        }

                        if (include) try members.append(storage, id);
                    }

                    var target_dependencies: std.ArrayList(Model.TargetDependency) = .empty;
                    if (text.field(call.arguments, "dependencies")) |list| {
                        var items: text.Parts = .{ .tokens = text.array(list) orelse &.{} };

                        while (items.next()) |item| {
                            if (text.literal(item)) |dependency| {
                                try target_dependencies.append(storage, .{ .name = dependency });
                            } else if (memberCall(item)) |dependency| {
                                const dependency_name = text.literal(text.field(dependency.arguments, "name") orelse &.{}) orelse continue;
                                try target_dependencies.append(storage, .{ .name = dependency_name, .package = text.literal(text.field(dependency.arguments, "package") orelse &.{}) });
                            }
                        }
                    }

                    try targets.append(storage, .{ .name = target_name, .kind = kind, .root = target_root, .files = try members.toOwnedSlice(storage), .dependencies = try target_dependencies.toOwnedSlice(storage) });
                }
            }

            try projects.append(storage, .{ .kind = .swift, .root = root, .name = name, .manifest = manifest, .targets = try targets.toOwnedSlice(storage), .dependencies = try dependencies.toOwnedSlice(storage), .products = try products.toOwnedSlice(storage) });
            break;
        }
    }

    try projects.appendSlice(storage, try @import("xcode.zig").discover(storage, scratch, sources, index));
    return projects.toOwnedSlice(storage);
}

fn memberCall(tokens: []const text.Token) ?text.Call {
    if (tokens.len < 2 or !tokens[0].is(".")) return null;

    return text.call(tokens, 1);
}
