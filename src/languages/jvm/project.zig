//! Static local project metadata. Build tools are never executed.

const std = @import("std");
const File = @import("../../repo/File.zig");
const r = @import("../../project/metadata.zig");
const Context = @import("../../project/DiscoveryContext.zig");
const syntax = @import("../../manifest/literals.zig");
const xmlValue = @import("../../manifest/xml.zig").value;

pub const supported_languages: []const @import("../registry.zig").Id = &.{ .java, .kotlin, .scala };

pub fn read(context: *Context, source: []const u8, _: []const u8) !bool {
    const storage = context.storage;
    const scratch = context.scratch;
    const sources = context.sources;
    var project = context.project;
    const root = project.root;
    const roots = &context.roots;
    const dependencies = &context.dependencies;
    const defaults: []const []const u8 = &.{ "src/main/java", "src/main/kotlin", "src/main/scala", "src/test/java", "src/test/kotlin", "src/test/scala" };
    try roots.appendSlice(scratch, try r.roots(storage, root, defaults));
    if (xmlValue(source, "artifactId")) |value| project.name = try r.copy(storage, value);
    if (xmlValue(source, "sourceDirectory")) |value| if (std.mem.indexOfScalar(u8, value, '$') == null) {
        try roots.append(scratch, try joined(storage, root, value));
    };

    // Literal Gradle project(':module') dependencies are local only.
    const tokens = syntax.lex(scratch, source) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => &.{},
    };

    for (tokens, 0..) |token, i| if (token.is("project")) {
        const call = syntax.call(tokens, i) orelse continue;
        const value = syntax.literal(call.arguments) orelse continue;
        const path = try scratch.dupe(u8, std.mem.trim(u8, value, ":"));
        std.mem.replaceScalar(u8, path, ':', '/');
        try dependencies.append(storage, .{ .alias = try r.copy(storage, value), .root = try joined(storage, gradleRoot(sources, root), path) });
    };

    context.project = project;

    return true;
}

fn joined(storage: std.mem.Allocator, root: []const u8, value: []const u8) ![]const u8 {
    return try r.path.rootPath(storage, root, value) orelse error.InvalidManifest;
}

fn gradleRoot(sources: []const File, root: []const u8) []const u8 {
    var selected: ?[]const u8 = null;

    for (sources) |file| {
        const name = std.fs.path.basename(file.path);
        if (!std.mem.eql(u8, name, "settings.gradle") and !std.mem.eql(u8, name, "settings.gradle.kts")) continue;
        const candidate = r.path.directory(file.path);
        if (!r.path.contains(candidate, root)) continue;
        if (selected == null or selected.?.len < candidate.len) selected = candidate;
    }

    return selected orelse root;
}

pub fn matches(name: []const u8) bool {
    return std.mem.eql(u8, name, "pom.xml") or std.mem.eql(u8, name, "build.gradle") or std.mem.eql(u8, name, "build.gradle.kts") or std.mem.eql(u8, name, "build.sbt");
}
