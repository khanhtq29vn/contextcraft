//! C ABI v1. Handles own their storage and must be released by this library.
//! Callers serialize mutation, access, and destruction of each handle.

const std = @import("std");
const memory = @import("contextcraft").memory;
const cc = @import("contextcraft");
const Engine = @import("Engine.zig");
const errors = @import("errors.zig");
const metadata = @import("metadata.zig");

const allocator = std.heap.c_allocator;
const Error = errors.Error;

const Bytes = extern struct {
    data: ?[*]const u8 = null,
    len: usize = 0,

    fn slice(self: Bytes) ![]const u8 {
        if (self.data) |data| return data[0..self.len];
        if (self.len == 0) return "";
        return error.InvalidArgument;
    }
};

const Input = extern struct {
    path: Bytes,
    source: Bytes,
    language: Bytes,
    has_source: u32,
};

fn configFrom(bytes: Bytes) !std.json.Parsed(cc.Config) {
    const text = try bytes.slice();

    return cc.Config.parse(allocator, if (text.len == 0) "{}" else text) catch |err| switch (err) {
        error.OutOfMemory,
        error.InvalidTokenBudget,
        error.InvalidFileSizeLimit,
        error.InvalidWorkerCount,
        error.InvalidSecretAllowPattern,
        => return err,
        else => return error.InvalidConfiguration,
    };
}

pub export fn cc_abi_version() u32 {
    return 1;
}

pub export fn cc_engine_new(output: ?*?*Engine, failure: ?*Error) c_int {
    errors.clear(failure);
    const out = output orelse return errors.fail(failure, error.InvalidArgument, null);
    out.* = null;
    out.* = Engine.create() catch |err| return errors.fail(failure, err, null);
    return 0;
}

pub export fn cc_engine_free(engine: ?*Engine) void {
    if (engine) |value| value.destroy();
}

pub export fn cc_engine_analyze_path(engine: ?*Engine, root_bytes: Bytes, config_bytes: Bytes, output: ?*?*cc.Analysis, failure: ?*Error) c_int {
    errors.clear(failure);
    const out = output orelse return errors.fail(failure, error.InvalidArgument, null);
    out.* = null;
    const self = engine orelse return errors.fail(failure, error.InvalidArgument, null);
    const root = root_bytes.slice() catch |err| return errors.fail(failure, err, null);
    if (root.len == 0 or std.mem.indexOfScalar(u8, root, 0) != null) return errors.fail(failure, error.InvalidPath, null);
    const config = configFrom(config_bytes) catch |err| return errors.fail(failure, err, null);
    defer {
        memory.wipeArena(config.arena);
        config.deinit();
    }
    const io = self.io_backend.io();

    var snapshot = cc.repo.scan.directory(allocator, io, root, config.value.scanOptions()) catch |err| return errors.fail(failure, err, null);
    defer snapshot.deinit();
    return finishSnapshot(self, &snapshot, config.value, root, out, failure);
}

/// Explicit paths use the same bounded, beneath-root loader as the native CLI.
pub export fn cc_engine_analyze_files(engine: ?*Engine, root_bytes: Bytes, paths: ?[*]const Bytes, count: usize, config_bytes: Bytes, output: ?*?*cc.Analysis, failure: ?*Error) c_int {
    errors.clear(failure);
    const out = output orelse return errors.fail(failure, error.InvalidArgument, null);
    out.* = null;
    const self = engine orelse return errors.fail(failure, error.InvalidArgument, null);
    if (count > 0 and paths == null) return errors.fail(failure, error.InvalidArgument, null);
    const root = root_bytes.slice() catch |err| return errors.fail(failure, err, null);
    if (root.len == 0 or std.mem.indexOfScalar(u8, root, 0) != null) return errors.fail(failure, error.InvalidPath, null);
    const config = configFrom(config_bytes) catch |err| return errors.fail(failure, err, null);
    defer {
        memory.wipeArena(config.arena);
        config.deinit();
    }

    var temporary = std.heap.ArenaAllocator.init(allocator);
    defer memory.deinitArena(&temporary);
    const scratch = temporary.allocator();
    const names = scratch.alloc([]const u8, count) catch |err| return errors.fail(failure, err, null);
    var seen: std.StringHashMapUnmanaged(void) = .empty;

    if (paths) |values| for (values[0..count], names, 0..) |value, *name, id| {
        const input = value.slice() catch |err| return errors.fail(failure, err, null);
        const diagnostic: cc.Diagnostic = .{ .file = id, .stage = .input };
        name.* = (cc.repo.path.normalize(scratch, "", input) catch |err| return errors.fail(failure, err, diagnostic)) orelse return errors.fail(failure, error.InvalidPath, diagnostic);
        const entry = seen.getOrPut(scratch, name.*) catch |err| return errors.fail(failure, err, diagnostic);
        if (entry.found_existing) return errors.fail(failure, error.DuplicatePath, diagnostic);
    };

    var snapshot = cc.repo.scan.readFiles(allocator, self.io_backend.io(), root, names, config.value.scanOptions()) catch |err| return errors.fail(failure, err, null);
    defer snapshot.deinit();

    for (snapshot.omissions) |omission| {
        const diagnostic: cc.Diagnostic = .{ .file = omission.file, .stage = .input };
        switch (omission.reason) {
            .binary, .invalid_utf8, .too_large => continue,
            .not_regular_file => return errors.fail(failure, error.InvalidPath, diagnostic),
            .unreadable => |err| return errors.fail(failure, err, diagnostic),
        }
    }

    return finishSnapshot(self, &snapshot, config.value, root, out, failure);
}

fn finishSnapshot(self: *Engine, snapshot: *cc.Snapshot, config: cc.Config, root: []const u8, out: *?*cc.Analysis, failure: ?*Error) c_int {
    const absolute = std.Io.Dir.cwd().realPathFileAlloc(self.io_backend.io(), root, allocator) catch |err| return errors.fail(failure, err, null);
    defer allocator.free(absolute);
    const analysis = allocator.create(cc.Analysis) catch |err| return errors.fail(failure, err, null);
    var diagnostic: ?cc.Diagnostic = null;

    analysis.* = self.value.analyzeSnapshot(snapshot, .{
        .workers = config.analysis_workers,
        .root_path = absolute,
        .include_directories = config.include_directories,
        .diagnostic = &diagnostic,
    }) catch |err| {
        allocator.destroy(analysis);
        return errors.fail(failure, err, diagnostic);
    };
    out.* = analysis;
    return 0;
}

pub export fn cc_engine_analyze_inputs(engine: ?*Engine, inputs: ?[*]const Input, count: usize, root_bytes: Bytes, config_bytes: Bytes, output: ?*?*cc.Analysis, failure: ?*Error) c_int {
    errors.clear(failure);
    const out = output orelse return errors.fail(failure, error.InvalidArgument, null);
    out.* = null;
    const self = engine orelse return errors.fail(failure, error.InvalidArgument, null);
    if (count > 0 and inputs == null) return errors.fail(failure, error.InvalidArgument, null);
    const config = configFrom(config_bytes) catch |err| return errors.fail(failure, err, null);
    defer {
        memory.wipeArena(config.arena);
        config.deinit();
    }
    const root = root_bytes.slice() catch |err| return errors.fail(failure, err, null);
    if (std.mem.indexOfScalar(u8, root, 0) != null) return errors.fail(failure, error.InvalidPath, null);

    var arena = std.heap.ArenaAllocator.init(allocator);
    defer memory.deinitArena(&arena);
    const converted = arena.allocator().alloc(cc.repo.Input, count) catch |err| return errors.fail(failure, err, null);

    if (inputs) |values| for (values[0..count], converted) |input, *target| {
        if (input.has_source > 1) return errors.fail(failure, error.InvalidArgument, null);
        const language = input.language.slice() catch |err| return errors.fail(failure, err, null);
        target.* = .{
            .path = input.path.slice() catch |err| return errors.fail(failure, err, null),
            .source = if (input.has_source == 1) input.source.slice() catch |err| return errors.fail(failure, err, null) else null,
            .language = if (language.len == 0) null else std.meta.stringToEnum(cc.analysis.languages.Id, language) orelse return errors.fail(failure, error.InvalidArgument, null),
        };
    };

    const analysis = allocator.create(cc.Analysis) catch |err| return errors.fail(failure, err, null);
    var diagnostic: ?cc.Diagnostic = null;
    analysis.* = self.value.analyze(converted, .{
        .workers = config.value.analysis_workers,
        .root_path = root,
        .include_directories = config.value.include_directories,
        .diagnostic = &diagnostic,
    }) catch |err| {
        allocator.destroy(analysis);
        return errors.fail(failure, err, diagnostic);
    };
    out.* = analysis;
    return 0;
}

pub export fn cc_analysis_free(analysis: ?*cc.Analysis) void {
    if (analysis) |value| {
        value.deinit();
        allocator.destroy(value);
    }
}

pub export fn cc_analysis_metadata(analysis: ?*const cc.Analysis, output: ?*Bytes, failure: ?*Error) c_int {
    errors.clear(failure);
    const out = output orelse return errors.fail(failure, error.InvalidArgument, null);
    out.* = .{};
    const value = analysis orelse return errors.fail(failure, error.InvalidArgument, null);
    const bytes = metadata.analysis(allocator, value) catch |err| return errors.fail(failure, err, null);
    out.* = .{ .data = bytes.ptr, .len = bytes.len };
    return 0;
}

pub export fn cc_engine_generate(engine: ?*Engine, analysis: ?*const cc.Analysis, config_bytes: Bytes, output: ?*?*cc.Artifact, failure: ?*Error) c_int {
    errors.clear(failure);
    const out = output orelse return errors.fail(failure, error.InvalidArgument, null);
    out.* = null;
    const self = engine orelse return errors.fail(failure, error.InvalidArgument, null);
    const value = analysis orelse return errors.fail(failure, error.InvalidArgument, null);
    const config = configFrom(config_bytes) catch |err| return errors.fail(failure, err, null);
    defer {
        memory.wipeArena(config.arena);
        config.deinit();
    }
    const artifact = allocator.create(cc.Artifact) catch |err| return errors.fail(failure, err, null);
    artifact.* = self.value.generate(value, config.value) catch |err| {
        allocator.destroy(artifact);
        return errors.fail(failure, err, null);
    };
    out.* = artifact;
    return 0;
}

pub export fn cc_artifact_free(artifact: ?*cc.Artifact) void {
    if (artifact) |value| {
        value.deinit();
        allocator.destroy(value);
    }
}

/// Borrowed until artifact destruction. Never pass this view to cc_buffer_free.
pub export fn cc_artifact_content(artifact: ?*const cc.Artifact, output: ?*Bytes, failure: ?*Error) c_int {
    errors.clear(failure);
    const out = output orelse return errors.fail(failure, error.InvalidArgument, null);
    out.* = .{};
    const value = artifact orelse return errors.fail(failure, error.InvalidArgument, null);
    out.* = .{ .data = value.content.ptr, .len = value.content.len };
    return 0;
}

pub export fn cc_artifact_metadata(artifact: ?*const cc.Artifact, output: ?*Bytes, failure: ?*Error) c_int {
    errors.clear(failure);
    const out = output orelse return errors.fail(failure, error.InvalidArgument, null);
    out.* = .{};
    const value = artifact orelse return errors.fail(failure, error.InvalidArgument, null);
    const bytes = metadata.artifact(allocator, value) catch |err| return errors.fail(failure, err, null);
    out.* = .{ .data = bytes.ptr, .len = bytes.len };
    return 0;
}

/// Releases owned metadata buffers only, then clears the caller's buffer.
pub export fn cc_buffer_free(buffer: ?*Bytes) void {
    if (buffer) |value| {
        if (value.data) |data| memory.free(allocator, data[0..value.len]);
        value.* = .{};
    }
}

pub export fn cc_tokenizer_new(encoding_bytes: Bytes, output: ?*?*cc.Tokenizer, failure: ?*Error) c_int {
    errors.clear(failure);
    const out = output orelse return errors.fail(failure, error.InvalidArgument, null);
    out.* = null;
    const name = encoding_bytes.slice() catch |err| return errors.fail(failure, err, null);
    const encoding = std.meta.stringToEnum(cc.tokenizer.Encoding, name) orelse return errors.fail(failure, error.InvalidArgument, null);
    const tokenizer = allocator.create(cc.Tokenizer) catch |err| return errors.fail(failure, err, null);
    tokenizer.* = cc.Tokenizer.init(encoding) catch |err| {
        allocator.destroy(tokenizer);
        return errors.fail(failure, err, null);
    };
    out.* = tokenizer;
    return 0;
}

pub export fn cc_tokenizer_free(tokenizer: ?*cc.Tokenizer) void {
    if (tokenizer) |value| {
        value.deinit();
        allocator.destroy(value);
    }
}

pub export fn cc_tokenizer_count_batch(tokenizer: ?*const cc.Tokenizer, texts: ?[*]const Bytes, count: usize, output: ?[*]usize, failure: ?*Error) c_int {
    errors.clear(failure);
    const self = tokenizer orelse return errors.fail(failure, error.InvalidArgument, null);
    if (count == 0) return 0;
    const values = texts orelse return errors.fail(failure, error.InvalidArgument, null);
    const out = output orelse return errors.fail(failure, error.InvalidArgument, null);

    for (values[0..count], out[0..count]) |value, *tokens| {
        const text = value.slice() catch |err| return errors.fail(failure, err, null);
        if (!std.unicode.utf8ValidateSlice(text)) return errors.fail(failure, error.InvalidUtf8, null);
        tokens.* = self.count(text) catch |err| return errors.fail(failure, err, null);
    }
    return 0;
}
