//! Bounded loopback server. Each request owns temporary storage.
//! Engine operations are serialized and all connection tasks are joined on exit.

const std = @import("std");
const memory = @import("contextcraft").memory;
const builtin = @import("builtin");
const cc = @import("contextcraft");
const api = @import("api.zig");

const Server = @This();

io: std.Io,
engine: *cc.Engine,
analysis: *const cc.Analysis,
artifact: *const cc.Artifact,
config: cc.Config,
authority: []const u8,
origin: []const u8,
token: []const u8,
mutex: std.Io.Mutex = .init,

pub fn run(io: std.Io, engine: *cc.Engine, analysis: *const cc.Analysis, artifact: *const cc.Artifact, config: cc.Config, port: u16, open_browser: bool) !void {
    _ = try api.Settings.from(config).apply(config);
    const address: std.Io.net.IpAddress = .{ .ip4 = .loopback(port) };
    var listener = try address.listen(io, .{});
    defer listener.deinit(io);
    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer memory.deinitArena(&arena);
    const storage = arena.allocator();
    const authority = try std.fmt.allocPrint(storage, "127.0.0.1:{d}", .{listener.socket.address.getPort()});
    const origin = try std.fmt.allocPrint(storage, "http://{s}", .{authority});
    var random: [32]u8 = undefined;
    defer memory.wipe(&random);
    try std.Io.randomSecure(io, &random);
    var token = std.fmt.bytesToHex(random, .lower);
    defer memory.wipe(&token);
    const url = try std.fmt.allocPrint(storage, "{s}/#{s}", .{ origin, token });
    std.debug.print("Playground: {s}\nPress Ctrl+C to stop. Repository analysis stays in this process.\n", .{url});

    var self: Server = .{
        .io = io,
        .engine = engine,
        .analysis = analysis,
        .artifact = artifact,
        .config = config,
        .authority = authority,
        .origin = origin,
        .token = &token,
    };
    var workers: std.Io.Group = .init;
    defer workers.cancel(io);

    for (0..8) |_| try workers.concurrent(io, worker, .{ &self, &listener });
    if (open_browser) try workers.concurrent(io, browserTask, .{ io, url });
    try workers.await(io);
}

fn browserTask(io: std.Io, url: []const u8) std.Io.Cancelable!void {
    openBrowser(io, url) catch |err| switch (err) {
        error.Canceled => return error.Canceled,
        else => std.debug.print("Could not open a browser. Open the playground URL above.\n", .{}),
    };
}

fn openBrowser(io: std.Io, url: []const u8) !void {
    const argv: []const []const u8 = switch (builtin.os.tag) {
        .macos => &.{ "open", url },
        .windows => &.{ "rundll32.exe", "url.dll,FileProtocolHandler", url },
        else => &.{ "xdg-open", url },
    };
    var child = try std.process.spawn(io, .{ .argv = argv, .stdin = .ignore, .stdout = .ignore, .stderr = .ignore });
    errdefer child.kill(io);
    const result = try child.wait(io);
    if (result != .exited or result.exited != 0) return error.BrowserOpenFailed;
}

fn worker(self: *Server, listener: *std.Io.net.Server) std.Io.Cancelable!void {
    while (true) {
        const stream = listener.accept(self.io) catch |err| switch (err) {
            error.Canceled => return error.Canceled,
            error.ConnectionAborted => continue,
            else => return,
        };
        defer stream.close(self.io);

        // Browser preconnections and incomplete bodies cannot occupy a worker forever.
        const Outcome = union(enum) { response: anyerror!void, timeout: std.Io.Cancelable!void };
        var results: [2]Outcome = undefined;
        var select = std.Io.Select(Outcome).init(self.io, &results);
        defer select.cancelDiscard();
        select.concurrent(.response, serveConnection, .{ self, stream }) catch continue;
        select.concurrent(.timeout, std.Io.sleep, .{ self.io, .fromSeconds(30), .awake }) catch continue;
        _ = try select.await();
    }
}

fn serveConnection(self: *Server, stream: std.Io.net.Stream) !void {
    var input_buffer: [8192]u8 = undefined;
    defer memory.wipe(&input_buffer);
    var output_buffer: [8192]u8 = undefined;
    defer memory.wipe(&output_buffer);
    var input = stream.reader(self.io, &input_buffer);
    var output = stream.writer(self.io, &output_buffer);
    var http = std.http.Server.init(&input.interface, &output.interface);
    var request = try http.receiveHead();
    var headers = request.iterateHeaders();
    var host: ?[]const u8 = null;
    var origin: ?[]const u8 = null;
    var token: ?[]const u8 = null;
    var duplicates = false;

    while (headers.next()) |header| {
        if (std.ascii.eqlIgnoreCase(header.name, "host")) {
            duplicates = duplicates or host != null;
            host = header.value;
        } else if (std.ascii.eqlIgnoreCase(header.name, "origin")) {
            duplicates = duplicates or origin != null;
            origin = header.value;
        } else if (std.ascii.eqlIgnoreCase(header.name, "x-contextcraft-token")) {
            duplicates = duplicates or token != null;
            token = header.value;
        }
    }

    if (duplicates or !std.mem.eql(u8, host orelse "", self.authority) or
        (origin != null and !std.mem.eql(u8, origin.?, self.origin)))
        return respond(&request, .forbidden, "Forbidden", "text/plain; charset=utf-8");

    if (request.head.expect != null) {
        request.head.expect = null;
        return respond(&request, .expectation_failed, "Expect is not supported", "text/plain; charset=utf-8");
    }
    if (request.head.method == .GET and std.mem.eql(u8, request.head.target, "/"))
        return respond(&request, .ok, @embedFile("index.html"), "text/html; charset=utf-8");

    const provided = token orelse return respond(&request, .unauthorized, "Session token required", "text/plain; charset=utf-8");
    if (provided.len != 64 or !std.crypto.timing_safe.eql([64]u8, provided[0..64].*, self.token[0..64].*))
        return respond(&request, .unauthorized, "Invalid session token", "text/plain; charset=utf-8");

    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer memory.deinitArena(&arena);
    const storage = arena.allocator();

    if (request.head.method == .GET and std.mem.eql(u8, request.head.target, "/api/state")) {
        const body = try api.snapshot(storage, self.analysis, self.artifact, self.config);
        return respond(&request, .ok, body, "application/json; charset=utf-8");
    }
    if (request.head.method != .POST or !std.mem.eql(u8, request.head.target, "/api/generate"))
        return respond(&request, .not_found, "Not found", "text/plain; charset=utf-8");

    if (!std.mem.eql(u8, request.head.content_type orelse "", "application/json"))
        return respond(&request, .unsupported_media_type, "Send application/json", "text/plain; charset=utf-8");
    if (request.head.transfer_encoding != .none or (request.head.content_length orelse 0) > 16 * 1024)
        return respond(&request, .payload_too_large, "Request body exceeds 16 KiB", "text/plain; charset=utf-8");

    var body_buffer: [1024]u8 = undefined;
    defer memory.wipe(&body_buffer);
    const reader = request.readerExpectNone(&body_buffer);
    const body = reader.allocRemaining(storage, .limited(16 * 1024)) catch
        return respond(&request, .bad_request, "Could not read request", "text/plain; charset=utf-8");
    const parsed = std.json.parseFromSlice(api.Settings, storage, body, .{}) catch
        return respond(&request, .bad_request, "Invalid settings", "text/plain; charset=utf-8");
    defer parsed.deinit();
    const config = parsed.value.apply(self.config) catch |err|
        return respond(&request, .bad_request, @errorName(err), "text/plain; charset=utf-8");
    const response = self.generate(storage, config) catch |err|
        return respond(&request, .unprocessable_entity, @errorName(err), "text/plain; charset=utf-8");

    return respond(&request, .ok, response, "application/json; charset=utf-8");
}

fn generate(self: *Server, storage: std.mem.Allocator, config: cc.Config) ![]u8 {
    try self.mutex.lock(self.io);
    defer self.mutex.unlock(self.io);
    var artifact = try self.engine.generate(self.analysis, config);
    defer artifact.deinit();

    return api.snapshot(storage, self.analysis, &artifact, config);
}

fn respond(request: *std.http.Server.Request, status: std.http.Status, body: []const u8, content_type: []const u8) !void {
    try request.respond(body, .{
        .status = status,
        .keep_alive = false,
        .extra_headers = &.{
            .{ .name = "content-type", .value = content_type },
            .{ .name = "cache-control", .value = "no-store" },
            .{ .name = "x-content-type-options", .value = "nosniff" },
            .{ .name = "referrer-policy", .value = "no-referrer" },
            .{ .name = "content-security-policy", .value = "default-src 'none'; script-src 'unsafe-inline' https://cdn.jsdelivr.net/npm/@tailwindcss/browser@4.3.0; style-src 'unsafe-inline'; connect-src 'self'; img-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'" },
        },
    });
}
