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

fn edge(analysis: *const cc.Analysis, importer: usize, dependency: usize) bool {
    for (analysis.graph.edges) |value| {
        if (value.importer == importer and value.dependency == dependency) return true;
    }

    return false;
}

test "Dart Pub packages resolve self imports path dependencies exports and parts" {
    var analysis = try cc.Analysis.init(std.testing.allocator, &.{
        .{ .path = "app/pubspec.yaml", .source = @embedFile("fixtures/dart/pubspec.yaml") },
        .{ .path = "app/lib/main.dart", .source = @embedFile("fixtures/dart/lib/main.dart") },
        .{ .path = "app/lib/message.dart", .source = @embedFile("fixtures/dart/lib/message.dart") },
        .{ .path = "app/lib/part.dart", .source = @embedFile("fixtures/dart/lib/part.dart") },
        .{ .path = "helper/pubspec.yaml", .source = "name: helper\n" },
        .{ .path = "helper/lib/helper.dart", .source = "const helper = 1;\n" },
        .{ .path = "app/lib/self.dart", .source = "import 'package:demo/message.dart';\n" },
    });
    defer analysis.deinit();
    try std.testing.expectEqual(@as(usize, 2), analysis.projects.projects.len);
    try std.testing.expect(edge(&analysis, 1, 2));
    try std.testing.expect(edge(&analysis, 1, 3));
    try std.testing.expect(edge(&analysis, 1, 5));
    try std.testing.expect(edge(&analysis, 3, 1));
    try std.testing.expect(edge(&analysis, 6, 2));
}

test "PowerShell dot sourcing module imports and module manifest paths resolve" {
    var analysis = try cc.Analysis.init(std.testing.allocator, &.{
        .{ .path = "main.ps1", .source = @embedFile("fixtures/powershell/main.ps1") },
        .{ .path = "helper.ps1", .source = @embedFile("fixtures/powershell/helper.ps1") },
        .{ .path = "Greeting.psd1", .source = @embedFile("fixtures/powershell/Greeting.psd1") },
        .{ .path = "Greeting.psm1", .source = @embedFile("fixtures/powershell/Greeting.psm1") },
    });
    defer analysis.deinit();
    try std.testing.expect(edge(&analysis, 0, 1));
    try std.testing.expect(edge(&analysis, 0, 2));
    try std.testing.expect(edge(&analysis, 2, 1));
    try std.testing.expect(edge(&analysis, 2, 3));
}

test "Astro frontmatter scripts styles and host assets retain original spans" {
    const source = @embedFile("fixtures/astro/Greeting.astro");
    var analysis = try cc.Analysis.init(std.testing.allocator, &.{
        .{ .path = "Greeting.astro", .source = source },
        .{ .path = "Card.astro", .source = @embedFile("fixtures/astro/Card.astro") },
        .{ .path = "message.ts", .source = @embedFile("fixtures/astro/message.ts") },
        .{ .path = "logo.svg", .source = @embedFile("fixtures/astro/logo.svg") },
        .{ .path = "client.ts", .source = @embedFile("fixtures/astro/client.ts") },
        .{ .path = "theme.css", .source = @embedFile("fixtures/astro/theme.css") },
    });
    defer analysis.deinit();
    for (1..6) |id| try std.testing.expect(edge(&analysis, 0, id));
    for (analysis.files[0].references) |reference| {
        switch (reference) {
            .module => |value| try std.testing.expect(value.span.valid(source)),
            else => {},
        }
    }
}

test "Nix literal paths and directory imports resolve without evaluating search paths" {
    var analysis = try cc.Analysis.init(std.testing.allocator, &.{
        .{ .path = "default.nix", .source = @embedFile("fixtures/nix/default.nix") },
        .{ .path = "helper.nix", .source = @embedFile("fixtures/nix/helper.nix") },
        .{ .path = "package/default.nix", .source = @embedFile("fixtures/nix/package/default.nix") },
        .{ .path = "asset.txt", .source = "asset" },
        .{ .path = "search.nix", .source = "import <nixpkgs>\n" },
    });
    defer analysis.deinit();
    for (1..4) |id| try std.testing.expect(edge(&analysis, 0, id));
    try std.testing.expectEqual(@as(usize, 3), analysis.graph.edges.len);
}

test "filename and shebang detection identifies languages" {
    const languages = cc.analysis.languages;
    try std.testing.expectEqual(languages.Id.dart, languages.detect("lib/main.dart").?);
    try std.testing.expectEqual(languages.Id.powershell, languages.detect("Module.psd1").?);
    try std.testing.expectEqual(languages.Id.powershell, languages.detect("Module.psm1").?);
    try std.testing.expectEqual(languages.Id.astro, languages.detect("Page.astro").?);
    try std.testing.expectEqual(languages.Id.nix, languages.detect("flake.nix").?);
    try std.testing.expectEqual(languages.Id.dart, languages.detectSource("script", "#!/usr/bin/env dart\n").?);
    try std.testing.expectEqual(languages.Id.powershell, languages.detectSource("script", "#!/usr/bin/env pwsh\n").?);
}

test "Dart workspaces and overrides preserve package visibility" {
    var analysis = try cc.Analysis.init(std.testing.allocator, &.{
        .{ .path = "pubspec.yaml", .source = "name: workspace\nworkspace:\n  - app\n  - helper\n" },
        .{ .path = "app/pubspec.yaml", .source = "name: app\ndependencies:\n  helper: any\n  outside: any\ndependency_overrides:\n  extra:\n    path: ../extra\n" },
        .{ .path = "helper/pubspec.yaml", .source = "name: helper\n" },
        .{ .path = "outside/pubspec.yaml", .source = "name: outside\n" },
        .{ .path = "app/lib/main.dart", .source = "import 'package:helper/helper.dart';\nimport 'package:outside/outside.dart';\nimport 'package:extra/extra.dart';\nimport 'package:helper/../outside.dart';\n" },
        .{ .path = "helper/lib/helper.dart", .source = "const helper = 1;" },
        .{ .path = "outside/lib/outside.dart", .source = "const outside = 1;" },
        .{ .path = "extra/lib/extra.dart", .source = "const extra = 1;" },
        .{ .path = "helper/outside.dart", .source = "const escaped = 1;" },
    });
    defer analysis.deinit();
    try std.testing.expectEqual(@as(usize, 1), analysis.projects.workspaces.len);
    try std.testing.expect(edge(&analysis, 4, 5));
    try std.testing.expect(edge(&analysis, 4, 7));
    try std.testing.expect(!edge(&analysis, 4, 6));
    try std.testing.expect(!edge(&analysis, 4, 8));
}

test "conditional Dart URIs preserve all literal alternatives" {
    var analysis = try cc.Analysis.init(std.testing.allocator, &.{
        .{ .path = "main.dart", .source = "import 'stub.dart' if (dart.library.io) 'io.dart' if (dart.library.html) 'web.dart';\n" },
        .{ .path = "stub.dart", .source = "const value = 0;" },
        .{ .path = "io.dart", .source = "const value = 1;" },
        .{ .path = "web.dart", .source = "const value = 2;" },
    });
    defer analysis.deinit();
    try std.testing.expect(!analysis.files[0].outline.has_syntax_errors);
    for (1..4) |id| try std.testing.expect(edge(&analysis, 0, id));
}

test "computed references stay unresolved and external paths cannot alias local files" {
    var analysis = try cc.Analysis.init(std.testing.allocator, &.{
        .{ .path = "main.ps1", .source = ". \"$unknown/helper.ps1\"\nImport-Module Microsoft.PowerShell.Management\n" },
        .{ .path = "helper.ps1", .source = "function Get-Value { 1 }" },
        .{ .path = "main.nix", .source = "{ name }: [ (import name) (import /helper.nix) (import ./dir/${name}.nix) ]\n" },
        .{ .path = "helper.nix", .source = "{}" },
        .{ .path = "dir/name.nix", .source = "{}" },
    });
    defer analysis.deinit();
    try std.testing.expectEqual(@as(usize, 0), analysis.graph.edges.len);
    var dynamic: usize = 0;

    for (analysis.resolutions) |resolution| switch (resolution.outcome) {
        .unresolved => |reason| if (reason == .dynamic) {
            dynamic += 1;
        },
        else => {},
    };
    try std.testing.expect(dynamic >= 3);
}

test "Nix flakes resolve local inputs and do not interpret arbitrary url strings" {
    var analysis = try cc.Analysis.init(std.testing.allocator, &.{
        .{ .path = "flake.nix", .source = "{ inputs.helper.url = \"path:./helper\"; inputs.other = { url = \"path:./other\"; }; unrelated.url = \"path:./ignored\"; }" },
        .{ .path = "helper/flake.nix", .source = "{}" },
        .{ .path = "other/flake.nix", .source = "{}" },
        .{ .path = "ignored/flake.nix", .source = "{}" },
    });
    defer analysis.deinit();
    try std.testing.expectEqual(@as(usize, 4), analysis.projects.projects.len);
    try std.testing.expect(edge(&analysis, 0, 1));
    try std.testing.expect(edge(&analysis, 0, 2));
    try std.testing.expect(!edge(&analysis, 0, 3));
}

test "language outlines render all detail tiers with deterministic workers" {
    const inputs: []const cc.Analysis.Input = &.{
        .{ .path = "main.dart", .source = @embedFile("fixtures/dart/lib/main.dart") },
        .{ .path = "main.ps1", .source = @embedFile("fixtures/powershell/main.ps1") },
        .{ .path = "Greeting.astro", .source = @embedFile("fixtures/astro/Greeting.astro") },
        .{ .path = "default.nix", .source = @embedFile("fixtures/nix/default.nix") },
    };
    var engine = try cc.Engine.init(std.testing.allocator);
    defer engine.deinit();
    var serial = try engine.analyze(inputs, .{ .workers = 1 });
    defer serial.deinit();
    var parallel = try engine.analyze(inputs, .{ .workers = 3 });
    defer parallel.deinit();
    try std.testing.expectEqualSlices(cc.graph.Edge, serial.graph.edges, parallel.graph.edges);
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const rendered = try cc.context.tiers.build(arena.allocator(), std.testing.allocator, parallel.files, .full);

    for (rendered) |file| for (file.content) |content| {
        try std.testing.expect(content != null);
    };

    for ([_]cc.Config.Format{ .markdown, .json, .xml }) |format| {
        const config: cc.Config = .{ .budget_tokens = 500, .output_format = format };
        var first = try engine.generate(&serial, config);
        defer first.deinit();
        var second = try engine.generate(&parallel, config);
        defer second.deinit();
        try std.testing.expect(first.tokens <= config.budget_tokens);
        try std.testing.expectEqualStrings(first.content, second.content);
    }
}

test "Dart path dependencies outside the snapshot do not reject a valid manifest" {
    var analysis = try cc.Analysis.init(std.testing.allocator, &.{
        .{ .path = "pubspec.yaml", .source = "name: app\ndependencies:\n  helper:\n    path: ../helper\n" },
        .{ .path = "main.dart", .source = "import 'package:helper/helper.dart';" },
    });
    defer analysis.deinit();
    try std.testing.expect(analysis.projects.projects[0].incomplete);
    try std.testing.expectEqual(@as(usize, 0), analysis.graph.edges.len);
}

test "PowerShell computed manifest values do not become literal module edges" {
    var analysis = try cc.Analysis.init(std.testing.allocator, &.{
        .{ .path = "Module.psd1", .source = "@{ RootModule = 'Wrong' + '.psm1'; Description = 'Other.psm1' }\n" },
        .{ .path = "Wrong.psm1", .source = "" },
        .{ .path = "Other.psm1", .source = "" },
    });
    defer analysis.deinit();
    try std.testing.expectEqual(@as(usize, 0), analysis.graph.edges.len);
}

test "PowerShell module names probe local module directories" {
    var analysis = try cc.Analysis.init(std.testing.allocator, &.{
        .{ .path = "main.ps1", .source = "iMpOrT-mOdUlE -nAmE 'Greeting'\n" },
        .{ .path = "Greeting/Greeting.psd1", .source = "@{ RootModule = 'Greeting.psm1' }\n" },
        .{ .path = "Greeting/Greeting.psm1", .source = "function Get-Greeting { 'hello' }\n" },
    });
    defer analysis.deinit();
    try std.testing.expect(edge(&analysis, 0, 1));
    try std.testing.expect(edge(&analysis, 1, 2));
    try std.testing.expectEqual(@as(usize, 1), analysis.projects.projects.len);
}

test "Nix and PowerShell literal file names retain percent and hash characters" {
    var analysis = try cc.Analysis.init(std.testing.allocator, &.{
        .{ .path = "main.ps1", .source = ". './helper%20#1.ps1'\n" },
        .{ .path = "helper%20#1.ps1", .source = "" },
        .{ .path = "main.nix", .source = "import \"./helper%20#1.nix\"\n" },
        .{ .path = "helper%20#1.nix", .source = "{}" },
    });
    defer analysis.deinit();
    try std.testing.expect(edge(&analysis, 0, 1));
    try std.testing.expect(edge(&analysis, 2, 3));
}

test "nested Nix flake attributes and PowerShell module specifications resolve" {
    var analysis = try cc.Analysis.init(std.testing.allocator, &.{
        .{ .path = "flake.nix", .source = "{ inputs = { helper.url = \"path:./helper\"; }; }" },
        .{ .path = "helper/flake.nix", .source = "{}" },
        .{ .path = "Module.psd1", .source = "@{ RequiredModules = @(@{ ModuleName = 'Helper'; ModuleVersion = '1.0' }) }" },
        .{ .path = "Helper/Helper.psd1", .source = "@{ RootModule = 'Helper.psm1' }" },
        .{ .path = "Helper/Helper.psm1", .source = "" },
    });
    defer analysis.deinit();
    try std.testing.expect(edge(&analysis, 0, 1));
    try std.testing.expect(edge(&analysis, 2, 3));
    try std.testing.expect(edge(&analysis, 3, 4));
}
