//! Immutable results own their arenas. Native parsing and temporary storage are separate.

const std = @import("std");
const memory = @import("../memory.zig");
const Diagnostic = @import("../Diagnostic.zig");
const Graph = @import("../graph/Graph.zig");
const Index = @import("../repo/Index.zig");
const Snapshot = @import("../repo/Snapshot.zig");
const languages = @import("../languages/registry.zig");
const Pool = @import("Pool.zig");
const Parser = @import("Parser.zig");
const repo_path = @import("../repo/path.zig");
const paths = @import("../resolve/relative.zig");
const discovery = @import("../project/discover.zig");
const resolver = @import("../resolve.zig");

pub const Input = File.Input;
pub const File = @import("../repo/File.zig");

pub const Edge = Graph.Edge;
pub const Resolution = paths.Resolution;
pub const Error = Parser.Error || error{ InvalidPath, DuplicatePath, InvalidManifest, InvalidCompilationDatabase, InvalidWorkerCount, Aborted };
pub const Options = resolver.Options;
const Analysis = @This();

/// Move-only. Backing allocator must outlive deinit. All slices expire then.
/// Read concurrently only after construction. deinit requires exclusive access.
arena: std.heap.ArenaAllocator,

/// Source allocations transferred from a snapshot use the arena's backing allocator.
source_buffers: []const []const u8 = &.{},

syntax_arenas: []std.heap.ArenaAllocator,
files: []const File,
index: Index,
graph: Graph,
resolutions: []const Resolution,
projects: @import("../project/Model.zig"),

/// Copies borrowed input buffers. IDs retain input order.
pub fn init(backing: std.mem.Allocator, inputs: []const Input) Error!Analysis {
    return initOptions(backing, inputs, .{});
}

pub fn initOptions(backing: std.mem.Allocator, inputs: []const Input, options: Options) Error!Analysis {
    if (options.diagnostic) |output| output.* = null;
    var parser = try Parser.init();
    defer parser.deinit();
    var pool: Pool = .{};
    defer pool.deinit();

    return initWithPool(backing, inputs, options, &parser, &pool);
}

pub fn initWithParser(backing: std.mem.Allocator, inputs: []const Input, options: Options, parser: *Parser) Error!Analysis {
    if (options.diagnostic) |output| output.* = null;
    var arena = std.heap.ArenaAllocator.init(backing);
    errdefer memory.deinitArena(&arena);
    const sources = try ownInputs(arena.allocator(), inputs, true, options.diagnostic);

    return finish(&arena, sources, options, parser, null);
}

pub fn initWithPool(backing: std.mem.Allocator, inputs: []const Input, options: Options, parser: *Parser, pool: *Pool) Error!Analysis {
    if (options.diagnostic) |output| output.* = null;
    var arena = std.heap.ArenaAllocator.init(backing);
    errdefer memory.deinitArena(&arena);
    const sources = try ownInputs(arena.allocator(), inputs, true, options.diagnostic);

    return finish(&arena, sources, options, parser, pool);
}

/// Consumes snapshot storage on success, leaving an empty, deinitializable snapshot.
/// On error the snapshot still owns all its data, including partial allocations.
/// Source buffers are reused. Callers must not use previous snapshot views after
/// the returned analysis is deinitialized.
pub fn fromSnapshot(snapshot: *Snapshot, options: Options, parser: *Parser, pool: *Pool) Error!Analysis {
    if (options.diagnostic) |output| output.* = null;
    const sources = try ownInputs(snapshot.arena.allocator(), snapshot.inputs, false, options.diagnostic);
    var result = try finish(&snapshot.arena, sources, options, parser, pool);
    result.source_buffers = snapshot.source_buffers;
    snapshot.* = .{ .arena = .init(snapshot.arena.child_allocator), .inputs = &.{}, .omissions = &.{} };

    return result;
}

fn ownInputs(storage: std.mem.Allocator, inputs: []const Input, copy_sources: bool, diagnostic: ?*?Diagnostic) Error![]File {
    const sources = try storage.alloc(File, inputs.len);

    for (inputs, sources, 0..) |input, *file, id| {
        errdefer Diagnostic.set(diagnostic, id, .input);
        const path = try repo_path.normalize(storage, "", input.path) orelse return error.InvalidPath;
        file.* = .{
            .path = path,
            .source = if (input.source) |source| (if (copy_sources) try storage.dupe(u8, source) else source) else null,
            .language = input.language orelse languages.detectSource(path, input.source),
        };
    }

    return sources;
}

fn finish(arena: *std.heap.ArenaAllocator, sources: []File, options: Options, parser: *Parser, pool: ?*Pool) Error!Analysis {
    const storage = arena.allocator();
    const index = try Index.init(storage, sources);
    var scratch_arena = std.heap.ArenaAllocator.init(arena.child_allocator);
    defer memory.deinitArena(&scratch_arena);
    const scratch = scratch_arena.allocator();

    if (options.workers > @import("../worker.zig").max_count) return error.InvalidWorkerCount;

    var serial_pool: Pool = .{};
    // An explicitly supplied parser remains a serial convenience entrypoint.
    const retained = try (pool orelse &serial_pool).analyze(parser, arena.child_allocator, storage, sources, if (pool == null) .{ .workers = 1, .diagnostic = options.diagnostic } else options);
    errdefer for (retained) |*owner| memory.deinitArena(owner);

    const projects = try discovery.discover(storage, scratch, sources, &index, options.diagnostic);
    _ = memory.resetArena(&scratch_arena, .free_all);
    var basic_arena = std.heap.ArenaAllocator.init(arena.child_allocator);
    defer memory.deinitArena(&basic_arena);
    const basic = try paths.resolve(basic_arena.allocator(), scratch, sources, &index);
    _ = memory.resetArena(&scratch_arena, .free_all);
    const resolved = try resolver.resolve(storage, scratch, sources, &index, projects, basic, options);
    const graph = try Graph.init(storage, sources.len, resolved.edges);

    // Finish every allocation before moving arena state. No retained allocator
    // points to this local owner. Index uses unmanaged storage for that reason.
    return .{ .arena = arena.*, .syntax_arenas = retained, .files = sources, .index = index, .graph = graph, .resolutions = resolved.resolutions, .projects = projects };
}

pub fn deinit(self: *Analysis) void {
    for (self.syntax_arenas) |*owner| memory.deinitArena(owner);
    for (self.source_buffers) |buffer| memory.free(self.arena.child_allocator, buffer);
    memory.deinitArena(&self.arena);
    self.* = undefined;
}
