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
        .{ .language = .python, .source = @embedFile("fixtures/python/app/auth.py") },
        .{ .language = .javascript, .source = "export function hello(name) { return name; }\n" },
        .{ .language = .typescript, .source = "export function hello(name: string): string { return name; }\n" },
        .{ .language = .rust, .source = "pub fn hello(name: &str) -> &str { name }\n" },
        .{ .language = .c, .source = "int hello(int value) { return value; }\n" },
        .{ .language = .cpp, .source = "class Hello { public: int value() { return 1; } };\n" },
        .{ .language = .scala, .source = "object Hello { def value(name: String): String = name }\n" },
        .{ .language = .csharp, .source = "class Hello { public int Value() { return 1; } }\n" },
        .{ .language = .css, .source = ".hello { color: red; }\n" },
        .{ .language = .scss, .source = "$color: red; .hello { color: $color; }\n" },
        .{ .language = .vue, .source = "<template><div>Hello</div></template>\n<script>export default { name: 'Hello' }</script>\n" },
        .{ .language = .svelte, .source = "<script>let name = 'Hello';</script>\n<h1>{name}</h1>\n" },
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
