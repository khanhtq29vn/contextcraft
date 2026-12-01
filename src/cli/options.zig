//! One option registry drives parsing, aliases, and grouped help.

const std = @import("std");

pub const Id = enum {
    help,
    version,
    quiet,
    stats,
    budget,
    focus,
    focus_file,
    tier,
    format,
    encoding,
    output,
    jobs,
    exclude,
    max_file_size,
    include_dir,
    gitignore,
    no_gitignore,
    default_excludes,
    no_default_excludes,
    hidden,
    no_hidden,
    config,
    no_config,
    secrets,
    secret_allow,
    playground,
    port,
    no_open,
};

const Group = enum { context, output, files, protection, config, playground, general };

pub const Spec = struct {
    id: Id,
    name: []const u8,
    short: ?[]const u8 = null,
    value: ?[]const u8 = null,
    expected: []const u8 = "a non-empty value",
    description: []const u8,
    group: Group,
};

pub const all = [_]Spec{
    .{ .id = .budget, .name = "--budget", .short = "-b", .value = "TOKENS", .expected = "a positive integer", .description = "Complete output token budget (default: 16000)", .group = .context },
    .{ .id = .focus, .name = "--focus", .value = "QUERY", .description = "Rank context for a task or question", .group = .context },
    .{ .id = .focus_file, .name = "--focus-file", .value = "PATTERN", .description = "Favor a path or glob (repeatable)", .group = .context },
    .{ .id = .tier, .name = "--tier", .value = "LEVEL", .expected = "tree, sigs, skel, or full", .description = "Maximum detail: tree, sigs, skel, full (default: full)", .group = .context },
    .{ .id = .format, .name = "--format", .short = "-f", .value = "FORMAT", .expected = "markdown, json, or xml", .description = "markdown, json, or xml (default: markdown)", .group = .output },
    .{ .id = .encoding, .name = "--encoding", .value = "ENCODING", .expected = "cl100k_base or o200k_base", .description = "cl100k_base or o200k_base (default: cl100k_base)", .group = .output },
    .{ .id = .output, .name = "--output", .short = "-o", .value = "PATH", .description = "Write atomically to a file, or - for stdout", .group = .output },
    .{ .id = .jobs, .name = "--jobs", .short = "-j", .value = "COUNT", .expected = "an integer from 0 to 8", .description = "Workers: 0 auto, 1 serial, up to 8 (default: 0)", .group = .files },
    .{ .id = .exclude, .name = "--exclude", .value = "PATTERN", .expected = "a .gitignore pattern without a leading ! or newline", .description = "Exclude a .gitignore-style pattern (repeatable)", .group = .files },
    .{ .id = .max_file_size, .name = "--max-file-size", .value = "SIZE", .expected = "bytes or an integer with KB, MB, GB, KiB, MiB, or GiB, below 4 GiB", .description = "Source limit in bytes or size units (default: 16MiB)", .group = .files },
    .{ .id = .include_dir, .name = "--include-dir", .value = "PATH", .description = "C/C++ include root relative to the repository (repeatable)", .group = .files },
    .{ .id = .gitignore, .name = "--gitignore", .description = "Respect .gitignore and .ignore rules (default)", .group = .files },
    .{ .id = .no_gitignore, .name = "--no-gitignore", .description = "Skip .gitignore and .ignore rules", .group = .files },
    .{ .id = .default_excludes, .name = "--default-excludes", .description = "Apply common and language exclusions (default)", .group = .files },
    .{ .id = .no_default_excludes, .name = "--no-default-excludes", .description = "Skip common and language exclusions", .group = .files },
    .{ .id = .hidden, .name = "--hidden", .description = "Include hidden paths (default)", .group = .files },
    .{ .id = .no_hidden, .name = "--no-hidden", .description = "Exclude hidden paths", .group = .files },
    .{ .id = .secrets, .name = "--secrets", .value = "redact|block|off", .expected = "redact, block, or off", .description = "Secret protection (default: redact)", .group = .protection },
    .{ .id = .secret_allow, .name = "--secret-allow", .value = "PATTERN", .expected = "a repository-relative pattern without a newline", .description = "Exempt a repository-relative path (repeatable)", .group = .protection },
    .{ .id = .config, .name = "--config", .value = "PATH", .description = "Load a JSON configuration file", .group = .config },
    .{ .id = .no_config, .name = "--no-config", .description = "Skip automatic .contextcraft.json loading", .group = .config },
    .{ .id = .playground, .name = "--playground", .description = "Serve the playground and open a browser", .group = .playground },
    .{ .id = .port, .name = "--port", .value = "PORT", .expected = "an integer from 0 to 65535", .description = "Playground port, 0 chooses an available port (default)", .group = .playground },
    .{ .id = .no_open, .name = "--no-open", .description = "Print the playground URL without opening a browser", .group = .playground },
    .{ .id = .stats, .name = "--stats", .short = "-s", .description = "Print token, file, graph, and detail counts to stderr", .group = .general },
    .{ .id = .quiet, .name = "--quiet", .short = "-q", .description = "Suppress scan notices", .group = .general },
    .{ .id = .version, .name = "--version", .short = "-V", .description = "Print the version", .group = .general },
    .{ .id = .help, .name = "--help", .short = "-h", .description = "Show this help", .group = .general },
};

const names = blk: {
    @setEvalBranchQuota(10000);
    var count: usize = all.len;
    for (all) |spec| if (spec.short != null) {
        count += 1;
    };
    var entries: [count]struct { []const u8, usize } = undefined;
    var index: usize = 0;

    for (all, 0..) |spec, id| {
        entries[index] = .{ spec.name, id };
        index += 1;
        if (spec.short) |short| {
            entries[index] = .{ short, id };
            index += 1;
        }
    }

    break :blk std.StaticStringMap(usize).initComptime(entries);
};

pub fn find(name: []const u8) ?Spec {
    return all[names.get(name) orelse return null];
}

pub const usage = blk: {
    @setEvalBranchQuota(20000);
    var text: []const u8 =
        "Build ranked repository context under an exact token budget.\n\n" ++
        "Usage: contextcraft [options] [DIRECTORY | FILE...]\n\n" ++
        "With no paths, scan the current directory. Supply one directory or multiple\n" ++
        "repository-relative files. Artifact output goes to stdout by default.\n";
    const groups = .{
        .{ Group.context, "Context" },      .{ Group.output, "Output" },
        .{ Group.files, "File discovery" }, .{ Group.protection, "Secret protection" },
        .{ Group.config, "Configuration" }, .{ Group.playground, "Playground" },
        .{ Group.general, "General" },
    };

    for (groups) |group| {
        text = text ++ "\n" ++ group[1] ++ ":\n";
        for (all) |spec| {
            if (spec.group != group[0]) continue;
            const name = if (spec.short) |short| short ++ ", " ++ spec.name else "    " ++ spec.name;
            const label = if (spec.value) |value| name ++ " <" ++ value ++ ">" else name;
            const padding: [34 - label.len]u8 = @splat(' ');
            text = text ++ "  " ++ label ++ padding ++ spec.description ++ "\n";
        }
    }

    break :blk text ++
        "\nExamples:\n" ++
        "  contextcraft -b 8000 --focus 'authentication flow' .\n" ++
        "  contextcraft -f json -o context.json --exclude 'tests/fixtures/' .\n" ++
        "  contextcraft --max-file-size 1MiB src/main.zig src/Engine.zig\n" ++
        "  contextcraft --playground --no-open .\n\n" ++
        "Long options accept --option=value. Value options also accept attached short\n" ++
        "values such as -b8000. Use -- before filenames that start with a dash.\n" ++
        "Repeated patterns extend configuration lists. Scalar CLI options override\n" ++
        "configuration values. Hidden paths are included, symlinks are not followed.\n" ++
        "Binary, oversized, and non-UTF-8 files remain path-only entries. Missing,\n" ++
        "unreadable, or nonregular inputs fail the command. Output files are excluded\n" ++
        "from directory scans. Output cannot replace an explicit input file.\n" ++
        "Explicit files bypass discovery exclusions. Playground options require\n" ++
        "--playground. Diagnostics go to stderr.\n";
};
