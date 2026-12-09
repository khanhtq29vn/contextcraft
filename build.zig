const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const grammars = b.dependency("grammars", .{ .target = target, .optimize = optimize });
    const tree_sitter_dep = b.dependency("tree_sitter", .{
        .target = target,
        .optimize = optimize,
    });
    tree_sitter_dep.artifact("tree-sitter").root_module.pic = true;
    const tree_sitter_api = b.addTranslateC(.{
        .root_source_file = tree_sitter_dep.path("lib/include/tree_sitter/api.h"),
        .target = target,
        .optimize = optimize,
    });
    const tree_sitter = tree_sitter_api.createModule();
    tree_sitter.linkLibrary(tree_sitter_dep.artifact("tree-sitter"));

    const quicktok = b.dependency("quicktok", .{
        .target = target,
        .optimize = optimize,
    });

    const toml = b.dependency("toml", .{
        .target = target,
        .optimize = optimize,
    });

    const yaml_dep = b.dependency("yaml", .{ .target = target, .optimize = optimize });
    const yaml = @import("src/build/yaml.zig").module(b, yaml_dep, target, optimize);

    const regex = b.dependency("regex", .{ .target = target, .optimize = optimize });

    const zlob = b.dependency("zlob", .{
        .target = target,
        .optimize = optimize,
    });

    const contextcraft = b.addModule("contextcraft", .{
        .pic = true,
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "grammars", .module = grammars.module("grammars") },
            .{ .name = "tree_sitter", .module = tree_sitter },
            .{ .name = "quicktok", .module = quicktok.module("quicktok") },
            .{ .name = "zlob", .module = zlob.module("zlob") },
            .{ .name = "toml", .module = toml.module("toml") },
            .{ .name = "yaml", .module = yaml },
            .{ .name = "regex", .module = regex.module("regex") },
        },
    });

    b.installArtifact(b.addLibrary(.{
        .name = "contextcraft",
        .linkage = .static,
        .root_module = contextcraft,
    }));

    const exe = b.addExecutable(.{
        .name = "contextcraft",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .strip = optimize == .fast or optimize == .small,
            .imports = &.{
                .{ .name = "contextcraft", .module = contextcraft },
            },
        }),
    });
    const build_options = b.addOptions();
    build_options.addOption([]const u8, "version", @import("build.zig.zon").version);
    exe.root_module.addOptions("build_options", build_options);

    const install_exe = b.addInstallArtifact(exe, .{});
    b.getInstallStep().dependOn(&install_exe.step);
    b.step("cli", "Build the standalone CLI and embedded playground").dependOn(&install_exe.step);

    const shared = b.addLibrary(.{
        .name = "contextcraft",
        .linkage = .dynamic,
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/capi/root.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
            .strip = optimize == .fast or optimize == .small,
            .imports = &.{.{ .name = "contextcraft", .module = contextcraft }},
        }),
    });
    const install_shared = b.addInstallArtifact(shared, .{});
    const install_header = b.addInstallFile(b.path("include/contextcraft.h"), "include/contextcraft.h");
    const native_step = b.step("python", "Build the shared C ABI for Python");
    native_step.dependOn(&install_shared.step);
    native_step.dependOn(&install_header.step);

    const abi_test = b.addExecutable(.{
        .name = "contextcraft-abi-test",
        .root_module = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true, .sanitize_c = .full }),
    });
    abi_test.root_module.addIncludePath(b.path("include"));
    abi_test.root_module.addCSourceFile(.{ .file = b.path("tests/abi.c"), .flags = &.{ "-std=c11", "-Wall", "-Wextra", "-Werror" } });
    abi_test.root_module.linkLibrary(shared);
    b.step("abi-test", "Run C ABI boundary checks and seeded malformed-input mutations").dependOn(&b.addRunArtifact(abi_test).step);

    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());
    run_cmd.addPassthruArgs();
    b.step("run", "Run the app").dependOn(&run_cmd.step);

    const benchmark = b.addExecutable(.{
        .name = "contextcraft-benchmark",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/benchmark/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "contextcraft", .module = contextcraft }},
        }),
    });
    const benchmark_run = b.addRunArtifact(benchmark);
    benchmark_run.addPassthruArgs();
    b.step("benchmark", "Measure scan, analysis, and context generation").dependOn(&benchmark_run.step);

    const language_fixtures = b.createModule(.{
        .root_source_file = b.path("tests/language_fixtures.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "contextcraft", .module = contextcraft }},
    });

    const test_step = b.step("test", "Run native unit and integration tests");
    for ([_][]const u8{ "src/root_test.zig", "tests/root.zig" }) |root| {
        const tests = b.addTest(.{ .root_module = b.createModule(.{
            .root_source_file = b.path(root),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "contextcraft", .module = contextcraft },
                .{ .name = "language_fixtures", .module = language_fixtures },
            },
        }) });
        test_step.dependOn(&b.addRunArtifact(tests).step);
    }
}
