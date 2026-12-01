const std = @import("std");
const memory = @import("contextcraft").memory;
const contextcraft = @import("contextcraft");
const Args = @import("Args.zig");
const configuration = @import("config.zig");
const Diagnostic = @import("Diagnostic.zig");
const Inputs = @import("Inputs.zig");

pub fn run(init: std.process.Init) !u8 {
    var arena = std.heap.ArenaAllocator.init(init.gpa);
    defer memory.deinitArena(&arena);
    const allocator = arena.allocator();
    const argv = try init.minimal.args.toSlice(allocator);
    var diagnostic: Diagnostic = .{};
    const options = Args.parse(allocator, argv, &diagnostic) catch |err| {
        if (err != error.InvalidArguments) return err;
        diagnostic.report();
        return 2;
    };
    if (options.help) {
        try std.Io.File.stdout().writeStreamingAll(init.io, @import("options.zig").usage);

        return 0;
    }
    if (options.version) {
        try std.Io.File.stdout().writeStreamingAll(init.io, "contextcraft " ++ @import("build_options").version ++ "\n");
        return 0;
    }

    const inputs = Inputs.init(allocator, init.io, options.targets, options.output_path, &diagnostic) catch |err| {
        switch (err) {
            error.InvalidArguments, error.InputFailure, error.OutputFailure => {
                diagnostic.report();
                return if (err == error.InvalidArguments) 2 else 1;
            },
            else => return err,
        }
    };
    const config_path = try configuration.resolvePath(allocator, options, inputs.root);
    var location: ?configuration.Location = null;
    const config = configuration.load(allocator, init.io, options, config_path, &location) catch |err| {
        if (err == error.OutOfMemory or err == error.Canceled) return err;
        if (config_path) |path| {
            if (location) |position| {
                std.debug.print("contextcraft: error: {s}:{d}:{d}: {s}\n", .{ path, position.line, position.column, Diagnostic.describe(err) });
            } else std.debug.print("contextcraft: error: configuration '{s}': {s}\n", .{ path, Diagnostic.describe(err) });
        } else std.debug.print("contextcraft: error: {s}\n", .{Diagnostic.describe(err)});
        return if (err == error.FileNotFound or err == error.AccessDenied or err == error.IsDir) 1 else 2;
    };

    var engine = try contextcraft.Engine.init(init.gpa);
    defer engine.deinit();

    // A single CLI generation has no later request to reuse retained capacity.
    if (!options.playground) engine.generation_scratch.limit = 0;

    var analysis = loadAnalysis(&engine, init.io, inputs, config) catch |err| {
        if (err == error.InputFailure) return 1;
        return err;
    };
    defer analysis.deinit();
    var artifact = try engine.generate(&analysis, config);
    defer artifact.deinit();
    if (!options.quiet and artifact.findings.len > 0) std.debug.print("Protected {d} potential secrets or sensitive files.\n", .{artifact.findings.len});
    if (options.output_path != null or !options.playground) {
        const path = options.output_path orelse "-";

        if (std.mem.eql(u8, path, "-")) {
            try std.Io.File.stdout().writeStreamingAll(init.io, artifact.content);
        } else @import("output.zig").write(init.io, path, artifact.content) catch |err| {
            if (err == error.OutOfMemory or err == error.Canceled) return err;
            std.debug.print("contextcraft: error: output '{s}': {s}\n", .{ path, Diagnostic.describe(err) });
            return 1;
        };
    }

    if (options.stats) {
        var counts: [4]usize = @splat(0);

        for (artifact.selection) |level| counts[@backingInt(level)] += 1;
        std.debug.print("{d}/{d} tokens; {d} files; {d} projects; {d} edges; TREE={d} SIGS={d} SKEL={d} FULL={d}\n", .{ artifact.tokens, config.budget_tokens, analysis.files.len, analysis.projects.projects.len, analysis.graph.edges.len, counts[0], counts[1], counts[2], counts[3] });
    }
    if (options.playground) try @import("playground/Server.zig").run(init.io, &engine, &analysis, &artifact, config, options.port orelse 0, options.open_browser);

    return 0;
}

fn loadAnalysis(engine: *contextcraft.Engine, io: std.Io, inputs: Inputs, config: contextcraft.Config) !contextcraft.Analysis {
    const backing = engine.backing;
    var options = config.scanOptions();
    const exclusions = if (inputs.excluded_output) |path|
        try std.mem.concat(backing, []const u8, &.{ options.exclude_paths, &.{path} })
    else
        null;
    defer if (exclusions) |paths| backing.free(paths);
    if (exclusions) |paths| options.exclude_paths = paths;

    var snapshot = (if (inputs.directory)
        contextcraft.repo.scan.directory(backing, io, inputs.root, options)
    else
        contextcraft.repo.scan.readFiles(backing, io, inputs.root, inputs.files, options)) catch |err| {
        if (err == error.OutOfMemory or err == error.Canceled) return err;
        const issue: Diagnostic = .{ .kind = .input_failure, .option = inputs.root, .expected = Diagnostic.describe(err) };
        issue.report();
        return error.InputFailure;
    };
    defer snapshot.deinit();

    for (snapshot.omissions) |omission| {
        const message = switch (omission.reason) {
            .unreadable => |err| Diagnostic.describe(err),
            .not_regular_file => "file became a symlink, directory, or special file during discovery",
            .binary, .invalid_utf8, .too_large => continue,
        };
        const issue: Diagnostic = .{ .kind = .input_failure, .option = snapshot.inputs[omission.file].path, .expected = message };
        issue.report();
        return error.InputFailure;
    }

    // Successful analysis consumes the snapshot. Failure leaves it owned here.
    var diagnostic: ?contextcraft.Diagnostic = null;

    return engine.analyzeSnapshot(&snapshot, .{ .include_directories = config.include_directories, .root_path = inputs.root, .workers = config.analysis_workers, .diagnostic = &diagnostic }) catch |err| {
        if (diagnostic) |detail| {
            const path = snapshot.inputs[detail.file].path;
            if (detail.position) |position| {
                std.debug.print("{s}:{d}:{d}: {s}: {s}\n", .{ path, position.line, position.column, @tagName(detail.stage), @errorName(err) });
            } else {
                std.debug.print("{s}: {s}: {s}\n", .{ path, @tagName(detail.stage), @errorName(err) });
            }
        }

        return err;
    };
}
