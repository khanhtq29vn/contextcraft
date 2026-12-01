//! Lazy cost refinement followed by exact whole-artifact enforcement.

const std = @import("std");
const memory = @import("../memory.zig");
const File = @import("../repo/File.zig");
const tiers = @import("tiers.zig");
const format = @import("format.zig");
const Config = @import("../Config.zig");
const Tokenizer = @import("quicktok").Tokenizer;

const Level = tiers.Level;
const Costs = [4]usize;

pub const Result = struct { content: []u8, tokens: usize, selection: []Level, listing_count: usize };

pub fn allocate(storage: std.mem.Allocator, backing: std.mem.Allocator, sources: []const File, rendered: []const tiers.FileTiers, scores: []const f64, tokenizer: *const Tokenizer, config: Config) !Result {
    const selection = try storage.alloc(Level, sources.len);
    const costs = try storage.alloc(Costs, sources.len);
    const raw_costs = try storage.alloc(Costs, sources.len);
    const exact = try storage.alloc([4]bool, sources.len);
    var has_source_tiers = false;
    var estimate: usize = 16;

    for (sources, rendered, raw_costs, costs, exact, selection) |file, content, *raw, *cost, *known, *level| {
        raw.* = @splat(0);
        known.* = .{ true, false, false, false };
        level.* = .tree;

        for (1..@as(usize, @backingInt(config.max_tier)) + 1) |i| {
            if (content.content[i]) |text| {
                // Estimates guide candidates only. They never establish budget fit.
                raw[i] = (text.len +| file.path.len +| 83) / 4;
                level.* = @fromBackingInt(@intCast(i));
            } else raw[i] = raw[i - 1];
        }

        cost.* = monotonicCosts(raw.*, known.*);
        estimate +|= cost[@backingInt(level.*)];
        has_source_tiers = has_source_tiers or level.* != .tree;
    }

    // Probe complete detail only when the cheap estimate suggests it could fit.
    // Large repositories proceed directly to selection instead of serializing
    // and tokenizing all source text just to discard that temporary artifact.
    if (estimate <= config.budget_tokens) {
        const full = try format.render(backing, sources, rendered, selection, sources.len, config.output_format);
        const full_tokens = tokenizer.count(full) catch |err| {
            memory.free(backing, full);

            return err;
        };

        if (full_tokens <= config.budget_tokens) return .{ .content = full, .tokens = full_tokens, .selection = selection, .listing_count = sources.len };
        memory.free(backing, full);
    }

    @memset(selection, .tree);

    var listing_count: usize = 0;
    const empty = try format.render(backing, sources, rendered, selection, 0, config.output_format);
    const framing = tokenizer.count(empty) catch |err| {
        memory.free(backing, empty);

        return err;
    };

    memory.free(backing, empty);
    if (framing > config.budget_tokens) return error.BudgetTooSmall;
    var low: usize = 0;
    var high = sources.len;
    var baseline = framing;

    while (low <= high) {
        const middle = low + (high - low) / 2;
        const candidate = try format.render(backing, sources, rendered, selection, middle, config.output_format);
        const count = tokenizer.count(candidate) catch |err| {
            memory.free(backing, candidate);

            return err;
        };

        memory.free(backing, candidate);
        const listing_limit = if (!has_source_tiers) config.budget_tokens else config.budget_tokens / 10;
        if (count <= config.budget_tokens and count -| framing <= listing_limit) {
            listing_count = middle;
            baseline = count;
            low = middle + 1;
        } else {
            if (middle == 0) break;
            high = middle - 1;
        }
    }

    while (true) {
        @memset(selection, .tree);
        var remaining = config.budget_tokens - baseline;
        var queue: std.PriorityQueue(Upgrade, void, Upgrade.compare) = .initContext({});
        defer queue.deinit(backing);

        for (sources, 0..) |_, id| {
            if (bestUpgrade(id, selection[id], rendered[id], costs[id], scores[id], remaining, config.max_tier)) |upgrade| try queue.push(backing, upgrade);
        }

        while (queue.pop()) |candidate| {
            const current = bestUpgrade(candidate.file, selection[candidate.file], rendered[candidate.file], costs[candidate.file], scores[candidate.file], remaining, config.max_tier) orelse continue;
            if (current.to != candidate.to or current.cost != candidate.cost) {
                try queue.push(backing, current);
                continue;
            }

            selection[current.file] = current.to;
            remaining -= current.cost;
            if (bestUpgrade(current.file, current.to, rendered[current.file], costs[current.file], scores[current.file], remaining, config.max_tier)) |next| try queue.push(backing, next);
        }

        var refined = false;

        for (sources, rendered, selection, raw_costs, exact, costs) |file, content, level, *raw, *known, *cost| {
            const i = @as(usize, @backingInt(level));
            if (!known[i]) {
                const block = try format.block(backing, file, content.content[i].?, level, config.output_format);
                defer memory.free(backing, block);
                raw[i] = try tokenizer.count(block);
                known[i] = true;
                refined = true;
            }

            cost.* = monotonicCosts(raw.*, known.*);
        }

        if (!refined) break;
    }

    while (true) {
        const output = try format.render(backing, sources, rendered, selection, listing_count, config.output_format);
        const count = tokenizer.count(output) catch |err| {
            memory.free(backing, output);

            return err;
        };

        if (count <= config.budget_tokens) return .{ .content = output, .tokens = count, .selection = selection, .listing_count = listing_count };
        memory.free(backing, output);

        var downgrade: ?struct { file: usize, to: Level, density: f64 } = null;

        for (selection, scores, costs, rendered, 0..) |level, score, cost, content, id| {
            for (0..@backingInt(level)) |lower| {
                if (content.content[lower] == null) continue;
                const saving = cost[@backingInt(level)] -| cost[lower];
                const target: Level = @fromBackingInt(@intCast(lower));
                const loss = score * (level.utility() - target.utility());
                const density = if (saving > 0) loss / @as(f64, @floatFromInt(saving)) else std.math.inf(f64);
                if (downgrade == null or density < downgrade.?.density) downgrade = .{ .file = id, .to = target, .density = density };
            }
        }

        if (downgrade) |choice| selection[choice.file] = choice.to else if (listing_count > 0) listing_count /= 2 else return error.BudgetTooSmall;
    }
}

// Unknown costs can be bounded by a counted higher tier. Prefix maxima retain
// nonnegative upgrade costs even when BPE makes actual tier costs nonmonotonic.
fn monotonicCosts(raw: Costs, known: [4]bool) Costs {
    var result = raw;

    for (1..4) |i| {
        if (!known[i]) {
            for (i + 1..4) |upper| {
                if (known[upper]) {
                    result[i] = @min(result[i], raw[upper]);
                    break;
                }
            }
        }

        result[i] = @max(result[i], result[i - 1]);
    }

    return result;
}

const Upgrade = struct {
    file: usize,
    to: Level,
    cost: usize,
    gain: f64,
    density: f64,

    fn compare(_: void, a: Upgrade, b: Upgrade) std.math.Order {
        const density = std.math.order(b.density, a.density);
        if (density != .eq) return density;
        const gain = std.math.order(b.gain, a.gain);
        if (gain != .eq) return gain;
        const cost = std.math.order(a.cost, b.cost);
        if (cost != .eq) return cost;

        return std.math.order(a.file, b.file);
    }
};

fn bestUpgrade(id: usize, from: Level, content: tiers.FileTiers, cost: Costs, score: f64, remaining: usize, maximum: Level) ?Upgrade {
    var best: ?Upgrade = null;

    for (@as(usize, @backingInt(from)) + 1..@as(usize, @backingInt(maximum)) + 1) |i| {
        if (content.content[i] == null) continue;
        const delta = cost[i] - cost[@backingInt(from)];
        if (delta > remaining) continue;
        const target: Level = @fromBackingInt(@intCast(i));
        const gain = score * (target.utility() - from.utility());
        if (gain <= 0) continue;
        const candidate: Upgrade = .{ .file = id, .to = target, .cost = delta, .gain = gain, .density = if (delta == 0) std.math.inf(f64) else gain / @as(f64, @floatFromInt(delta)) };
        if (best == null or Upgrade.compare({}, candidate, best.?) == .lt) best = candidate;
    }

    return best;
}
