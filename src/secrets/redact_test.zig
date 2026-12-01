const std = @import("std");
const cc = @import("contextcraft");

test "redaction remaps enclosing outlines without changing borrowed sources" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const source = "prefix SECRET suffix";
    const files = [_]cc.repo.File{.{
        .path = "notes.txt",
        .source = source,
        .language = null,
        .outline = .{ .signatures = &.{.{ .start = 0, .end = source.len }} },
    }};
    const protected = try cc.secrets.redact.prepare(arena.allocator(), &files, &.{.{
        .file = 0,
        .span = .{ .start = 7, .end = 13 },
        .rule = .aws_access_key,
    }});
    try std.testing.expectEqualStrings("prefix [REDACTED] suffix", protected[0].source.?);
    try std.testing.expectEqual(protected[0].source.?.len, protected[0].outline.signatures[0].end);
    try std.testing.expectEqualStrings(source, files[0].source.?);
    try std.testing.expectEqual(source.len, files[0].outline.signatures[0].end);
}

test "redaction rejects out of bounds and split UTF-8 spans" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const files = [_]cc.repo.File{.{ .path = "notes.txt", .source = "日本語", .language = null }};
    for ([_]cc.analysis.Span{ .{ .start = 1, .end = 3 }, .{ .start = 0, .end = 100 } }) |span| {
        try std.testing.expectError(error.InvalidSecretSpan, cc.secrets.redact.prepare(arena.allocator(), &files, &.{.{
            .file = 0,
            .span = span,
            .rule = .aws_access_key,
        }}));
    }
}

test "sensitive filenames remain protected across case variations" {
    var engine = try cc.Engine.init(std.testing.allocator);
    defer engine.deinit();
    const source = "CUSTOM=synthetic-private-value\n";

    for ([_][]const u8{ ".ENV", ".Env.Local", "nested/.NETRC", "Credentials.json", "ID_ED25519", "SERVICE-ACCOUNT.JSON" }) |path| {
        try std.testing.expect(cc.secrets.Policy.sensitivePath(path));
        var analysis = try engine.analyze(&.{.{ .path = path, .source = source }}, .{});
        defer analysis.deinit();
        var artifact = try engine.generate(&analysis, .{});
        defer artifact.deinit();
        try std.testing.expect(std.mem.indexOf(u8, artifact.content, source) == null);
        try std.testing.expect(artifact.findings.len > 0);
        try std.testing.expectError(error.SecretsDetected, engine.generate(&analysis, .{ .secrets = .{ .mode = .block } }));
    }

    try std.testing.expect(!cc.secrets.Policy.sensitivePath("environment.txt"));
    try std.testing.expect(!cc.secrets.Policy.sensitivePath("mycredentials.json"));
}
