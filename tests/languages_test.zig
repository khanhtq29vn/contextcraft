const std = @import("std");
const cc = @import("contextcraft");

test "every registered grammar accepts its extraction queries" {
    var parser = try cc.analysis.Parser.init();
    defer parser.deinit();

    for (cc.analysis.languages.descriptors) |language| {
        try parser.prepare(language.id);
    }
}

test "language fixtures expose declarations and valid source spans" {
    const Fixture = struct { language: cc.analysis.languages.Id, source: []const u8 };
    const fixtures = [_]Fixture{
        .{ .language = .dart, .source = @embedFile("fixtures/dart/lib/main.dart") },
        .{ .language = .powershell, .source = @embedFile("fixtures/powershell/main.ps1") },
        .{ .language = .astro, .source = @embedFile("fixtures/astro/Greeting.astro") },
        .{ .language = .nix, .source = @embedFile("fixtures/nix/default.nix") },
        .{ .language = .python, .source = @embedFile("fixtures/python/app/auth.py") },
        .{ .language = .javascript, .source = @embedFile("fixtures/javascript/main.js") },
        .{ .language = .typescript, .source = @embedFile("fixtures/typescript/main.ts") },
        .{ .language = .rust, .source = @embedFile("fixtures/rust/src/lib.rs") },
        .{ .language = .c, .source = @embedFile("fixtures/c/main.c") },
        .{ .language = .cpp, .source = @embedFile("fixtures/cpp/main.cpp") },
        .{ .language = .scala, .source = @embedFile("fixtures/scala/app/Main.scala") },
        .{ .language = .csharp, .source = @embedFile("fixtures/csharp/app/Main.cs") },
        .{ .language = .css, .source = @embedFile("fixtures/css/main.css") },
        .{ .language = .scss, .source = @embedFile("fixtures/scss/main.scss") },
        .{ .language = .vue, .source = @embedFile("fixtures/vue/Greeting.vue") },
        .{ .language = .svelte, .source = @embedFile("fixtures/svelte/Greeting.svelte") },
        .{ .language = .go, .source = @embedFile("fixtures/go/greeting.go") },
        .{ .language = .java, .source = @embedFile("fixtures/java/Greeting.java") },
        .{ .language = .ruby, .source = @embedFile("fixtures/ruby/greeting.rb") },
        .{ .language = .php, .source = @embedFile("fixtures/php/greeting.php") },
        .{ .language = .kotlin, .source = @embedFile("fixtures/kotlin/Greeting.kt") },
        .{ .language = .swift, .source = @embedFile("fixtures/swift/Greeting.swift") },
        .{ .language = .zig, .source = @embedFile("fixtures/zig/greeting.zig") },
    };
    var parser = try cc.analysis.Parser.init();
    defer parser.deinit();
    var storage = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer storage.deinit();
    var scratch = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer scratch.deinit();

    for (fixtures) |fixture| {
        const result = try parser.analyze(storage.allocator(), scratch.allocator(), fixture.language, fixture.source);
        errdefer std.debug.print("language fixture: {s}\n", .{@tagName(fixture.language)});
        try std.testing.expect(!result.outline.has_syntax_errors);
        try std.testing.expect(result.outline.signatures.len > 0);

        for ([_][]const cc.analysis.Span{ result.outline.imports, result.outline.signatures, result.outline.documentation, result.outline.extras }) |spans| {
            for (spans) |span| try std.testing.expect(span.valid(fixture.source));
        }
        _ = scratch.reset(.retain_capacity);
        _ = storage.reset(.retain_capacity);
    }
}
