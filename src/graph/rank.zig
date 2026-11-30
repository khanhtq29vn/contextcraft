//! Field-weighted BM25 relevance, one-hop focus diffusion, and personalized PageRank.

const std = @import("std");
const lexical = @import("lexical.zig");
const dense = @import("dense.zig");
const zlob = @import("zlob");
const Graph = @import("Graph.zig");
const File = @import("../repo/File.zig");
const Config = @import("../Config.zig");

/// Caller owns the returned scores. Temporary allocations are released internally.
pub fn score(allocator: std.mem.Allocator, sources: []const File, edges: []const Graph.Edge, config: Config) ![]f64 {
    var scratch = std.heap.ArenaAllocator.init(allocator);
    defer scratch.deinit();
    const graph = try Graph.init(scratch.allocator(), sources.len, edges);

    return scoreWithScratch(allocator, scratch.allocator(), sources, graph, config);
}

/// Reuses Analysis's cached degree array for repeated context generation.
pub fn scoreGraph(allocator: std.mem.Allocator, sources: []const File, graph: Graph, config: Config) ![]f64 {
    var scratch = std.heap.ArenaAllocator.init(allocator);
    defer scratch.deinit();

    return scoreWithScratch(allocator, scratch.allocator(), sources, graph, config);
}

/// Results use storage. Work uses a distinct arena that can be reset on return.
pub fn scoreWithScratch(storage: std.mem.Allocator, scratch: std.mem.Allocator, sources: []const File, graph: Graph, config: Config) ![]f64 {
    return storage.dupe(f64, try scoreScratch(scratch, sources, graph, config));
}

fn scoreScratch(allocator: std.mem.Allocator, sources: []const File, graph: Graph, config: Config) ![]f64 {
    const edges = graph.edges;
    const count = sources.len;
    const preferences = try allocator.alloc(f64, count);
    if (count == 0) return preferences;
    @memset(preferences, 1);
    var terms: std.ArrayList([]const u8) = .empty;
    var query = std.mem.tokenizeAny(u8, config.focus_query, " \t\r\n.,:;/-_()[]{}");

    while (query.next()) |term| {
        var exists = false;

        for (terms.items) |other| {
            if (std.ascii.eqlIgnoreCase(term, other)) exists = true;
        }

        if (!exists) try terms.append(allocator, term);
    }

    const n: f64 = @floatFromInt(count);
    var focused = false;

    for (sources, preferences) |file, *preference| {
        for (config.focus_files) |pattern| {
            const clean = std.mem.trimEnd(u8, pattern, "/");
            if (clean.len == 0) continue;
            if (@import("../repo/path.zig").contains(clean, file.path) or std.mem.eql(u8, std.fs.path.basename(file.path), clean) or
                zlob.fnmatch.fnmatch(pattern, file.path, .{ .doublestar_recursive = true }))
            {
                preference.* += 1;
                focused = true;
                break;
            }
        }
    }

    if (terms.items.len > 0) {
        const lengths = try allocator.alloc([4]usize, count);
        const frequency_count = std.math.mul(usize, terms.items.len, count) catch return error.OutOfMemory;
        const frequencies_by_term = try allocator.alloc([4]usize, frequency_count);
        const field_frequencies = try allocator.alloc(usize, terms.items.len);
        var means: [4]f64 = @splat(0);

        for (sources, lengths, 0..) |file, *row, file_id| {
            const source = file.source orelse "";

            for (row, 0..) |*length, f| {
                length.* = switch (f) {
                    0 => lexical.countAll(file.path, terms.items, field_frequencies),
                    1 => lexical.countSpans(source, file.outline.signatures, terms.items, field_frequencies),
                    2 => lexical.countSpans(source, file.outline.documentation, terms.items, field_frequencies),
                    3 => lexical.countAll(source, terms.items, field_frequencies),
                    else => unreachable,
                };

                for (field_frequencies, 0..) |frequency, term_id| {
                    frequencies_by_term[term_id * count + file_id][f] = frequency;
                }

                means[f] += @floatFromInt(length.*);
            }
        }

        for (&means) |*mean| mean.* /= n;
        const weights = [_]f64{ 5, 4, 2.5, 1 };

        for (0..terms.items.len) |term_id| {
            const frequencies = frequencies_by_term[term_id * count ..][0..count];
            var document_frequency: usize = 0;

            for (frequencies) |frequency| {
                var any = false;

                for (frequency) |value| any = any or value > 0;

                if (any) document_frequency += 1;
            }

            const df: f64 = @floatFromInt(document_frequency);
            const idf = @log(1 + (n - df + 0.5) / (df + 0.5));

            for (lengths, frequencies, preferences) |row, frequency, *preference| {
                var weighted: f64 = 0;

                for (row, 0..) |field_length, f| {
                    if (frequency[f] == 0) continue;
                    const tf: f64 = @floatFromInt(frequency[f]);
                    const length: f64 = @floatFromInt(field_length);
                    weighted += weights[f] * tf / (0.25 + 0.75 * length / means[f]);
                }

                if (weighted > 0) preference.* += 3.5 * idf * weighted * 2.2 / (weighted + 1.2);
            }
        }
    }

    const degree = graph.out_degree;
    if (focused or terms.items.len > 0) {
        const original = try allocator.dupe(f64, preferences);
        const sorted = try allocator.dupe(f64, preferences);
        std.mem.sort(f64, sorted, {}, std.sort.asc(f64));
        const median = sorted[count / 2];

        for (edges) |edge| {
            if (original[edge.importer] > 1.5 * median) preferences[edge.dependency] += 0.3 * (original[edge.importer] - median) / @as(f64, @floatFromInt(degree[edge.importer]));
        }
    }

    normalize(preferences);
    var current = try allocator.dupe(f64, preferences);
    var next = try allocator.alloc(f64, count);

    for (0..200) |_| {
        var dangling: f64 = 0;

        for (current, degree) |rank, d| {
            if (d == 0) {
                dangling += rank;
            }
        }

        dense.initialize(next, preferences, 0.15 + 0.85 * dangling);

        for (edges) |edge| next[edge.dependency] += 0.85 * current[edge.importer] / @as(f64, @floatFromInt(degree[edge.importer]));
        var change: f64 = 0;

        for (current, next) |old, new| change += @abs(old - new);
        std.mem.swap([]f64, &current, &next);
        if (change < n * 0.000001) break;
    }

    normalize(current);

    return current;
}

fn normalize(values: []f64) void {
    var sum: f64 = 0;

    for (values) |value| sum += value;
    if (sum > 0) dense.divide(values, sum);
}
