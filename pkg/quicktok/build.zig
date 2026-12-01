const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const upstream = b.dependency("upstream", .{});

    const native = addBindings(b, target, optimize);
    const module = b.addModule("quicktok", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "quicktok_c", .module = native.bindings }},
    });

    for ([_][]const u8{ "uniclass.bin", "uniclass_o200k.bin" }) |file| {
        module.addAnonymousImport(file, .{
            .root_source_file = upstream.path(b.pathJoin(&.{ "data", file })),
        });
    }

    module.addAnonymousImport("cl100k.tables", .{ .root_source_file = native.cl100k });
    module.addAnonymousImport("o200k.tables", .{ .root_source_file = native.o200k });

    const tests = b.addTest(.{ .root_module = module });
    b.step("test", "Run wrapper tests").dependOn(&b.addRunArtifact(tests).step);
}

fn addBindings(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.Optimize,
) struct { bindings: *std.Build.Module, cl100k: std.Build.LazyPath, o200k: std.Build.LazyPath } {
    const dependency = b.dependency("upstream", .{});
    const module = b.createModule(.{
        .target = target,
        .optimize = optimize,
        .link_libc = true,
        .link_libcpp = true,
        .pic = true,
    });
    const generated = @import("src/patches.zig").prepare(b, dependency);

    const trie = generated.getDirectory().path(b, "trie2_mb.cpp");

    module.addIncludePath(generated.getDirectory());
    module.addIncludePath(dependency.path("include"));
    module.addIncludePath(dependency.path("src"));
    module.addIncludePath(b.path("src"));
    module.addCSourceFile(.{ .file = b.path("src/tokenizer.cpp"), .flags = &.{"-std=c++20"} });
    module.addCSourceFile(.{ .file = trie, .flags = &.{"-std=c++20"} });

    const library = b.addLibrary(.{
        .name = "quicktok_native",
        .linkage = .static,
        .root_module = module,
    });
    b.installArtifact(library);

    // Build this tool for the host even when the library is cross-compiled.
    const host = b.createModule(.{ .target = b.graph.host, .optimize = .fast, .link_libc = true, .link_libcpp = true });
    host.addIncludePath(generated.getDirectory());
    host.addIncludePath(dependency.path("include"));
    host.addIncludePath(dependency.path("src"));
    host.addIncludePath(b.path("src"));
    host.addCSourceFile(.{ .file = b.path("src/generate_tables.cpp"), .flags = &.{"-std=c++20"} });
    host.addCSourceFile(.{ .file = trie, .flags = &.{ "-std=c++20", "-DQUICKTOK_TABLE_GENERATOR" } });
    const builder = b.addExecutable(.{ .name = "quicktok-table-builder", .root_module = host });
    const cl100k = b.addRunArtifact(builder);
    cl100k.addFileArg(dependency.path("data/cl100k.vocab"));
    const cl100k_tables = cl100k.addOutputFileArg("cl100k.tables");
    const o200k = b.addRunArtifact(builder);
    o200k.addFileArg(dependency.path("data/o200k.vocab"));
    const o200k_tables = o200k.addOutputFileArg("o200k.tables");

    const api = b.addTranslateC(.{
        .root_source_file = b.path("src/tokenizer.h"),
        .target = target,
        .optimize = optimize,
    });
    api.addIncludePath(dependency.path("include"));
    const bindings = api.createModule();
    bindings.linkLibrary(library);

    return .{ .bindings = bindings, .cl100k = cl100k_tables, .o200k = o200k_tables };
}
