const std = @import("std");
const cc = @import("contextcraft");
const registry = @import("options.zig");
pub const Diagnostic = @import("Diagnostic.zig");

const Args = @This();

targets: []const []const u8,
excludes: []const []const u8,
focus_files: []const []const u8,
include_directories: []const []const u8,
config_path: ?[]const u8 = null,
no_config: bool = false,
help: bool = false,
version: bool = false,
quiet: bool = false,
output_path: ?[]const u8 = null,
stats: bool = false,
playground: bool = false,
port: ?u16 = null,
open_browser: bool = true,
analysis_workers: ?usize = null,
secret_mode: ?cc.secrets.Policy.Mode = null,
secret_allow_paths: []const []const u8 = &.{},
budget_tokens: ?usize = null,
max_file_size_bytes: ?usize = null,
focus_query: ?[]const u8 = null,
output_format: ?cc.Config.Format = null,
tokenizer_encoding: ?cc.tokenizer.Encoding = null,
max_tier: ?cc.context.tiers.Level = null,
respect_gitignore: ?bool = null,
use_default_excludes: ?bool = null,
include_hidden: ?bool = null,

/// Returned strings borrow argv. Arrays use allocator, which must be an arena.
/// This stage performs no filesystem access.
pub fn parse(allocator: std.mem.Allocator, argv: []const [:0]const u8, diagnostic: *Diagnostic) !Args {
    var targets: std.ArrayList([]const u8) = .empty;
    var excludes: std.ArrayList([]const u8) = .empty;
    var focus_files: std.ArrayList([]const u8) = .empty;
    var include_directories: std.ArrayList([]const u8) = .empty;
    var secret_allow_paths: std.ArrayList([]const u8) = .empty;
    var options: Args = .{ .targets = &.{}, .excludes = &.{}, .focus_files = &.{}, .include_directories = &.{} };
    var positional_only = false;
    var index: usize = 1;

    while (index < argv.len) : (index += 1) {
        const arg = argv[index];
        if (positional_only or !std.mem.startsWith(u8, arg, "-") or std.mem.eql(u8, arg, "-")) {
            if (arg.len == 0) {
                diagnostic.* = .{ .kind = .empty_path };
                return error.InvalidArguments;
            }
            try targets.append(allocator, arg);
            continue;
        }
        if (std.mem.eql(u8, arg, "--")) {
            positional_only = true;
            continue;
        }

        const parsed = parseOption(arg) orelse {
            diagnostic.* = .{ .kind = .unknown_option, .option = arg };
            return error.InvalidArguments;
        };
        const spec = parsed.spec;

        if (spec.value == null) {
            if (parsed.value != null) {
                diagnostic.* = .{ .kind = .unexpected_value, .option = spec.name };
                return error.InvalidArguments;
            }
            switch (spec.id) {
                .help => {
                    options.help = true;
                    return options;
                },
                .version => {
                    options.version = true;
                    return options;
                },
                .quiet => options.quiet = true,
                .stats => options.stats = true,
                .playground => options.playground = true,
                .no_open => options.open_browser = false,
                .no_config => options.no_config = true,
                .gitignore => options.respect_gitignore = true,
                .no_gitignore => options.respect_gitignore = false,
                .default_excludes => options.use_default_excludes = true,
                .no_default_excludes => options.use_default_excludes = false,
                .hidden => options.include_hidden = true,
                .no_hidden => options.include_hidden = false,
                else => unreachable,
            }
            continue;
        }

        const value = parsed.value orelse value: {
            if (index + 1 >= argv.len or std.mem.startsWith(u8, argv[index + 1], "--") or parseOption(argv[index + 1]) != null) {
                diagnostic.* = .{ .kind = .missing_value, .option = spec.name, .expected = spec.expected };
                return error.InvalidArguments;
            }
            index += 1;
            break :value argv[index];
        };
        if (value.len == 0 and spec.id != .focus) return invalid(diagnostic, spec, value);

        switch (spec.id) {
            .port => {
                const number = try integer(value, spec, diagnostic);
                if (number > std.math.maxInt(u16)) return invalid(diagnostic, spec, value);
                options.port = @intCast(number);
            },
            .jobs => {
                const number = try integer(value, spec, diagnostic);
                if (number > 8) return invalid(diagnostic, spec, value);
                options.analysis_workers = number;
            },
            .budget => {
                const number = try integer(value, spec, diagnostic);
                if (number == 0) return invalid(diagnostic, spec, value);
                options.budget_tokens = number;
            },
            .max_file_size => options.max_file_size_bytes = try fileSize(value, spec, diagnostic),
            .format => options.output_format = std.meta.stringToEnum(cc.Config.Format, value) orelse return invalid(diagnostic, spec, value),
            .encoding => options.tokenizer_encoding = std.meta.stringToEnum(cc.tokenizer.Encoding, value) orelse return invalid(diagnostic, spec, value),
            .tier => options.max_tier = std.meta.stringToEnum(cc.context.tiers.Level, value) orelse return invalid(diagnostic, spec, value),
            .secrets => options.secret_mode = std.meta.stringToEnum(cc.secrets.Policy.Mode, value) orelse return invalid(diagnostic, spec, value),
            .focus => options.focus_query = value,
            .focus_file => try focus_files.append(allocator, value),
            .include_dir => try include_directories.append(allocator, value),
            .secret_allow => {
                const policy: cc.secrets.Policy = .{ .allow_paths = &.{value} };
                policy.validate() catch return invalid(diagnostic, spec, value);
                try secret_allow_paths.append(allocator, value);
            },
            .config => options.config_path = value,
            .output => options.output_path = value,
            .exclude => {
                if (value[0] == '!' or std.mem.indexOfAny(u8, value, "\r\n") != null) return invalid(diagnostic, spec, value);
                try excludes.append(allocator, value);
            },
            else => unreachable,
        }
    }

    if (options.no_config and options.config_path != null) {
        diagnostic.* = .{ .kind = .conflict, .option = "--config", .value = "--no-config" };
        return error.InvalidArguments;
    }
    if (options.quiet and options.stats) {
        diagnostic.* = .{ .kind = .conflict, .option = "--quiet", .value = "--stats" };
        return error.InvalidArguments;
    }
    if (!options.playground and (options.port != null or !options.open_browser)) {
        diagnostic.* = .{ .kind = .requires_playground, .option = if (options.port != null) "--port" else "--no-open" };
        return error.InvalidArguments;
    }

    if (targets.items.len == 0) try targets.append(allocator, ".");
    options.targets = try targets.toOwnedSlice(allocator);
    options.excludes = try excludes.toOwnedSlice(allocator);
    options.focus_files = try focus_files.toOwnedSlice(allocator);
    options.include_directories = try include_directories.toOwnedSlice(allocator);
    options.secret_allow_paths = try secret_allow_paths.toOwnedSlice(allocator);

    return options;
}

const ParsedOption = struct { spec: registry.Spec, value: ?[]const u8 = null };

fn parseOption(arg: []const u8) ?ParsedOption {
    if (std.mem.startsWith(u8, arg, "--")) {
        const end = std.mem.indexOfScalar(u8, arg, '=') orelse arg.len;
        return .{ .spec = registry.find(arg[0..end]) orelse return null, .value = if (end < arg.len) arg[end + 1 ..] else null };
    }
    if (registry.find(arg)) |spec| return .{ .spec = spec };
    if (arg.len <= 2) return null;
    const spec = registry.find(arg[0..2]) orelse return null;
    if (spec.value == null) return null;
    const start: usize = if (arg[2] == '=') 3 else 2;

    return .{ .spec = spec, .value = arg[start..] };
}

fn invalid(diagnostic: *Diagnostic, spec: registry.Spec, value: []const u8) error{InvalidArguments} {
    diagnostic.* = .{ .kind = .invalid_value, .option = spec.name, .value = value, .expected = spec.expected };
    return error.InvalidArguments;
}

fn integer(value: []const u8, spec: registry.Spec, diagnostic: *Diagnostic) !usize {
    if (value.len == 0 or !std.ascii.isDigit(value[0])) return invalid(diagnostic, spec, value);

    return std.fmt.parseInt(usize, value, 10) catch return invalid(diagnostic, spec, value);
}

fn fileSize(value: []const u8, spec: registry.Spec, diagnostic: *Diagnostic) !usize {
    var end: usize = 0;
    while (end < value.len and (std.ascii.isDigit(value[end]) or value[end] == '_')) end += 1;
    if (end == 0) return invalid(diagnostic, spec, value);
    const amount = try integer(value[0..end], spec, diagnostic);
    const suffix = value[end..];
    const Unit = struct { name: []const u8, multiplier: usize };
    const units = [_]Unit{
        .{ .name = "", .multiplier = 1 },                    .{ .name = "B", .multiplier = 1 },
        .{ .name = "KB", .multiplier = 1000 },               .{ .name = "MB", .multiplier = 1000 * 1000 },
        .{ .name = "GB", .multiplier = 1000 * 1000 * 1000 }, .{ .name = "KiB", .multiplier = 1024 },
        .{ .name = "MiB", .multiplier = 1024 * 1024 },       .{ .name = "GiB", .multiplier = 1024 * 1024 * 1024 },
    };

    for (units) |unit| {
        if (!std.ascii.eqlIgnoreCase(suffix, unit.name)) continue;
        const size = std.math.mul(usize, amount, unit.multiplier) catch return invalid(diagnostic, spec, value);
        if (size >= std.math.maxInt(u32)) return invalid(diagnostic, spec, value);
        return size;
    }

    return invalid(diagnostic, spec, value);
}
