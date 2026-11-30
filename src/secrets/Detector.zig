//! Immutable patterns with exclusive scratch reused by serial and parallel scans.

const std = @import("std");
const regex = @import("regex");
const File = @import("../repo/File.zig");
const Span = @import("../analysis/Outline.zig").Span;
const Finding = @import("Finding.zig");
const Policy = @import("Policy.zig");
const KeywordIndex = @import("KeywordIndex.zig");
const rules = @import("rules.zig");
const limits = @import("limits.zig");
const threading = @import("../worker.zig");

const Detector = @This();

backing: std.mem.Allocator,
programs: [rules.definitions.len]regex.Program,
scratch: regex.Scratch,
keywords: KeywordIndex,
capacity: regex.program.Capacity,
worker_scratch: [threading.max_count - 1]?regex.Scratch = @splat(null),

pub fn init(backing: std.mem.Allocator) !Detector {
    var programs: [rules.definitions.len]regex.Program = undefined;
    var initialized: usize = 0;
    errdefer for (programs[0..initialized]) |*program| program.deinit(backing);
    var capacity: regex.program.Capacity = .{ .states = 0, .classes = 0, .dfa_states = limits.dfa_states };
    var compilation = std.heap.ArenaAllocator.init(backing);
    defer compilation.deinit();

    for (rules.definitions, &programs) |definition, *program| {
        // Isolate compiler temporaries, including partial allocations on failure.
        // Only the compact immutable program survives this iteration.
        const compiled = try regex.Program.compile(compilation.allocator(), definition.pattern, .{ .bytes = true, .case_insensitive = definition.case_insensitive });
        program.* = try compiled.dupe(backing);
        _ = compilation.reset(.free_all);
        initialized += 1;
        var required = program.capacity();
        required.dfa_states = limits.dfa_states;
        capacity = capacity.max(required);
    }

    var scratch = try regex.Scratch.initCapacity(backing, capacity);
    errdefer scratch.deinit(backing);
    const keywords = try KeywordIndex.init(backing);
    scratch.step_budget = limits.step_budget;

    return .{ .backing = backing, .programs = programs, .scratch = scratch, .keywords = keywords, .capacity = capacity };
}

pub fn deinit(self: *Detector) void {
    self.releaseWorkers();

    self.keywords.deinit(self.backing);
    self.scratch.deinit(self.backing);

    for (&self.programs) |*program| program.deinit(self.backing);
    self.* = undefined;
}

/// Result uses arena storage. Failure must abort generation, never mean no match.
/// Findings are sorted by file, location, and start. Overlaps are merged.
pub fn scan(self: *Detector, storage: std.mem.Allocator, files: []const File, policy: Policy) ![]const Finding {
    try policy.validate();
    if (policy.mode == .off) return &.{};
    var findings: std.ArrayList(Finding) = .empty;

    for (files, 0..) |file, id| try self.scanFile(&self.scratch, storage, &findings, id, file, policy);

    return merge(findings.items);
}

/// Workers share immutable patterns and borrow exclusive cached regex scratch.
/// Findings borrow only the caller's result arena. Worker arenas are released
/// before returning.
pub fn scanParallel(self: *Detector, backing: std.mem.Allocator, storage: std.mem.Allocator, files: []const File, policy: Policy, workers: usize) ![]const Finding {
    return @import("scan.zig").parallel(self, backing, storage, files, policy, workers);
}

/// Release cached worker state after joining. The primary scratch stays reusable.
pub fn releaseWorkers(self: *Detector) void {
    for (&self.worker_scratch) |*slot| {
        if (slot.*) |*scratch| scratch.deinit(self.backing);
        slot.* = null;
    }
}

/// Initialize exclusive worker state before spawning, then reuse it across scans.
pub fn prepareWorkers(self: *Detector, count: usize) !void {
    if (count > self.worker_scratch.len) return error.InvalidWorkerCount;

    for (self.worker_scratch[0..count]) |*slot| {
        if (slot.* == null) slot.* = try regex.Scratch.initCapacity(self.backing, self.capacity);
        slot.*.?.step_budget = self.scratch.step_budget;
    }
}

/// One file is always scanned by one worker, using its exclusive regex scratch.
pub fn scanFile(self: *const Detector, scratch: *regex.Scratch, storage: std.mem.Allocator, findings: *std.ArrayList(Finding), id: usize, file: File, policy: Policy) !void {
    if (policy.allows(file.path)) return;
    try self.scanText(scratch, storage, findings, id, .path, file.path);
    const source = file.source orelse return;
    if (Policy.sensitivePath(file.path)) {
        try append(storage, findings, .{ .file = id, .span = .{ .start = 0, .end = source.len }, .rule = .sensitive_file });
    } else try self.scanText(scratch, storage, findings, id, .source, source);
}

/// Sort and merge only after all workers have joined. Raw matches retain the
/// same global limit as serial scanning, including overlapping matches.
pub fn finish(storage: std.mem.Allocator, matches: []Finding) ![]const Finding {
    return storage.dupe(Finding, try merge(matches));
}

/// The returned prefix borrows the mutable input storage.
pub fn merge(matches: []Finding) ![]const Finding {
    if (matches.len > limits.max_findings) return error.TooManySecretFindings;
    std.mem.sort(Finding, matches, {}, lessThan);
    var count: usize = 0;

    for (matches) |finding| {
        if (count > 0) {
            const previous = &matches[count - 1];
            if (previous.file == finding.file and previous.location == finding.location and finding.span.start < previous.span.end) {
                previous.span.end = @max(previous.span.end, finding.span.end);
                if (finding.rule == .sensitive_file) previous.rule = .sensitive_file;
                continue;
            }
        }

        matches[count] = finding;
        count += 1;
    }

    return matches[0..count];
}

fn scanText(self: *const Detector, scratch: *regex.Scratch, storage: std.mem.Allocator, findings: *std.ArrayList(Finding), file: usize, location: Finding.Location, source: []const u8) !void {
    const candidates = self.keywords.candidates(source);

    for (rules.definitions, &self.programs, 0..) |definition, *program, id| {
        if (candidates & (@as(u64, 1) << @intCast(id)) == 0) continue;
        var iterator = program.iterator(scratch, source);

        while (try iterator.next()) |match| {
            var span: Span = .{ .start = match.start, .end = match.end };

            switch (definition.id) {
                .private_key => {
                    span.end = privateKeyEnd(source, span);
                    iterator.pos = span.end;
                },
                .credential_assignment => {
                    span = assignmentValue(source, span) orelse continue;
                    iterator.pos = @max(iterator.pos, span.end);
                    if (placeholder(source[span.start..span.end])) continue;
                },
                .bearer_token => {
                    span.start += "Bearer".len;

                    while (span.start < span.end and (source[span.start] == ' ' or source[span.start] == '\t')) span.start += 1;
                },
                .url_credentials => {
                    span.start += (std.mem.indexOf(u8, source[span.start..span.end], "://") orelse unreachable) + 3;
                    span.end -= 1; // Keep the scheme, '@', and hostname readable.
                },
                else => {},
            }

            if (span.start == span.end) continue;
            // Byte-mode matching may end inside a UTF-8 code point. Expand safely.
            while (span.start > 0 and source[span.start] & 0xc0 == 0x80) span.start -= 1;

            while (span.end < source.len and source[span.end] & 0xc0 == 0x80) span.end += 1;
            try append(storage, findings, .{ .file = file, .location = location, .span = span, .rule = definition.id });
        }
    }
}

fn append(storage: std.mem.Allocator, findings: *std.ArrayList(Finding), finding: Finding) !void {
    if (findings.items.len >= limits.max_findings) return error.TooManySecretFindings;
    try findings.append(storage, finding);
}

fn lessThan(_: void, a: Finding, b: Finding) bool {
    if (a.file != b.file) return a.file < b.file;
    if (a.location != b.location) return @backingInt(a.location) < @backingInt(b.location);
    if (a.span.start != b.span.start) return a.span.start < b.span.start;
    if (a.span.end != b.span.end) return a.span.end > b.span.end;

    return @backingInt(a.rule) < @backingInt(b.rule);
}

fn assignmentValue(source: []const u8, match: Span) ?Span {
    const text = source[match.start..match.end];
    var separator = std.mem.indexOfAny(u8, text, ":=") orelse unreachable;
    if (text[separator] == ':') {
        const rest = std.mem.trimStart(u8, text[separator + 1 ..], " \t");
        if (std.mem.startsWith(u8, rest, "[]const") or std.mem.startsWith(u8, rest, "?[]const")) separator += 1 + (std.mem.indexOfScalar(u8, text[separator + 1 ..], '=') orelse unreachable);
    }

    var start = match.start + separator + 1;

    while (start < source.len and (source[start] == ' ' or source[start] == '\t')) start += 1;
    if (start == source.len) return null;
    // Rust raw strings keep their delimiters. Only the complete value is masked.
    if (source[start] == 'r') {
        var opening = start + 1;

        while (opening < source.len and source[opening] == '#') opening += 1;
        if (opening < source.len and source[opening] == '"') {
            const hashes = opening - start - 1;
            var end = opening + 1;

            while (end < source.len) : (end += 1) {
                if (source[end] != '"' or source.len - end - 1 < hashes) continue;
                if (std.mem.allEqual(u8, source[end + 1 .. end + 1 + hashes], '#')) return .{ .start = opening + 1, .end = end };
            }

            return .{ .start = opening + 1, .end = source.len };
        }
    }

    const quote = source[start];
    if (quote != '"' and quote != '\'' and quote != '`') {
        var end = start;

        while (end < source.len and std.mem.indexOfScalar(u8, " \t\r\n,;#}", source[end]) == null) end += 1;
        if (end - start < 8) return null;
        // Expressions and member/index access are references, not stored values.
        // Provider-specific rules still detect tokens containing these characters.
        for (source[start..end]) |byte| {
            if (!std.ascii.isAlphanumeric(byte) and std.mem.indexOfScalar(u8, "_/+~$!@%=-", byte) == null) return null;
        }

        return .{ .start = start, .end = end };
    }

    const triple = start + 2 < source.len and source[start + 1] == quote and source[start + 2] == quote;
    const width: usize = if (triple) 3 else 1;
    start += width;
    var end = start;

    while (end < source.len) {
        if (source[end] == '\\') {
            end += @min(@as(usize, 2), source.len - end);
            continue;
        }

        if (source[end] == quote and (!triple or (end + 2 < source.len and source[end + 1] == quote and source[end + 2] == quote))) return .{ .start = start, .end = end };
        end += 1;
    }

    // Unterminated values are protected through EOF rather than partially emitted.
    return .{ .start = start, .end = source.len };
}

fn placeholder(value: []const u8) bool {
    if (std.mem.startsWith(u8, value, "${") or std.mem.startsWith(u8, value, "<") or std.ascii.startsWithIgnoreCase(value, "your_") or std.ascii.startsWithIgnoreCase(value, "process.env.")) return true;

    for ([_][]const u8{ "example", "placeholder", "REDACTED", "null", "undefined", "true", "false" }) |word| {
        if (std.ascii.eqlIgnoreCase(value, word)) return true;
    }

    return std.mem.trim(u8, value, "*xX").len == 0;
}

fn privateKeyEnd(source: []const u8, header: Span) usize {
    const label = source[header.start + "-----BEGIN ".len .. header.end - "-----".len];
    var offset = header.end;

    while (std.mem.indexOfPos(u8, source, offset, "-----END ")) |start| {
        const end = start + "-----END ".len;
        if (std.mem.startsWith(u8, source[end..], label) and std.mem.startsWith(u8, source[end + label.len ..], "-----")) return end + label.len + 5;
        offset = end;
    }

    // An incomplete key must not leak the remaining key material.
    return source.len;
}
