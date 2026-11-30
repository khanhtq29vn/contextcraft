//! Adapt the pinned YAML parser for bounded, silent manifest decoding.

const std = @import("std");

pub fn module(b: *std.Build, dependency: *std.Build.Dependency, target: std.Build.ResolvedTarget, optimize: std.builtin.OptimizeMode) *std.Build.Module {
    const generated = b.addWriteFiles();
    const root = generated.add("lib.zig", "pub const Parser = @import(\"Parser.zig\");\npub const Tree = @import(\"Tree.zig\");\npub const Token = @import(\"Tokenizer.zig\").Token;\n");
    var directory = dependency.builder.root.openDir(b.graph.io, "src", .{}) catch @panic("unable to open zig-yaml sources");
    defer directory.close(b.graph.io);

    inline for (.{ "Tree.zig", "Yaml.zig", "stringify.zig" }) |name| {
        _ = generated.addCopyFile(dependency.path("src/" ++ name), name);
    }
    inline for (.{ "Parser", "Yaml" }) |name| {
        _ = generated.addCopyDirectory(dependency.path("src/" ++ name), name, .{});
    }

    const silent_log = "const log = struct { fn debug(comptime _: []const u8, _: anytype) void {} };";
    const tokenizer = directory.readFileAlloc(b.graph.io, "Tokenizer.zig", b.allocator, .limited(1 << 20)) catch @panic("unable to read zig-yaml tokenizer");
    _ = generated.add("Tokenizer.zig", replaceOnce(b, tokenizer, "const log = std.log.scoped(.tokenizer);", silent_log));

    var parser = directory.readFileAlloc(b.graph.io, "Parser.zig", b.allocator, .limited(1 << 20)) catch @panic("unable to read zig-yaml parser");
    parser = replaceOnce(b, parser, "const log = std.log.scoped(.parser);", silent_log);
    parser = replaceOnce(
        b,
        parser,
        "    var self: Parser = .{ .source = source, .errors = undefined };\n    try self.errors.init(gpa);\n    return self;",
        "    return .{ .source = source, .errors = try ErrorBundle.Wip.init(gpa) };",
    );
    parser = replaceOnce(b, parser, "\nsource: []const u8,\n", "\nsource: []const u8,\ndepth: usize = 0,\n");
    const value_header = "fn value(self: *Parser, gpa: Allocator) ParseError!Node.OptionalIndex {";
    parser = replaceOnce(b, parser, value_header, value_header ++ "\n    if (self.depth >= 64) return error.MalformedYaml;\n    self.depth += 1;\n    defer self.depth -= 1;");
    parser = replaceOnce(b, parser, "        .literal => if (", "        .flow_map_start => { self.token_it.seekBy(-1); return self.flowMap(gpa); },\n        .literal, .single_quoted, .double_quoted => if (");
    const quoted_branch = "        .single_quoted, .double_quoted => {\n            // leaf value\n            self.token_it.seekBy(-1);\n            return self.leafValue(gpa);\n        },\n";
    parser = replaceOnce(b, parser, quoted_branch, "");
    parser = replaceOnce(b, parser, "            .literal => {},\n            .doc_start", "            .literal, .single_quoted, .double_quoted => {},\n            .doc_start");

    parser = replaceOnce(
        b,
        parser,
        "    const value_index = try self.value(gpa);\n\n        if (value_index.unwrap())",
        "    const value_index = try self.mappingValue(gpa, key_pos);\n\n        if (value_index.unwrap())",
    );

    // Keep quoted scalar decoding compatible with the manifest adapter.
    const quote_start = std.mem.indexOf(u8, parser, "fn parseDoubleQuoted(") orelse @panic("zig-yaml quoted parser changed");
    const quote_end = std.mem.indexOfPos(u8, parser, quote_start, "\nfn rawString(") orelse @panic("zig-yaml quoted parser changed");
    parser = std.mem.concat(b.allocator, u8, &.{ parser[0..quote_start], @embedFile("yaml_parser.zig"), parser[quote_end..] }) catch @panic("out of memory");
    _ = generated.add("Parser.zig", parser);

    return b.createModule(.{ .root_source_file = root, .target = target, .optimize = optimize });
}

fn replaceOnce(b: *std.Build, source: []const u8, needle: []const u8, replacement: []const u8) []u8 {
    if (std.mem.count(u8, source, needle) != 1) @panic("zig-yaml source changed. Review the pinned parser adaptation");
    return std.mem.replaceOwned(u8, b.allocator, source, needle, replacement) catch @panic("out of memory");
}
