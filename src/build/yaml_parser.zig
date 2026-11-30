// Source fragment inserted into the pinned upstream Parser module.
// Flow mappings and quoted keys retain the previous manifest reader's coverage.

fn parseDoubleQuoted(self: *Parser, gpa: Allocator, raw: []const u8) ParseError!String {
    const decoded = std.json.parseFromSliceLeaky([]const u8, gpa, raw, .{ .allocate = .alloc_always }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.InvalidEscapeSequence,
    };
    defer gpa.free(decoded);
    return self.addString(gpa, decoded);
}

fn flowMap(self: *Parser, gpa: Allocator) ParseError!Node.OptionalIndex {
    const index = try self.nodes.addOne(gpa);
    const start = try self.expectToken(.flow_map_start, &.{});
    var entries: std.ArrayListUnmanaged(Map.Entry) = .empty;
    defer entries.deinit(gpa);

    const end = while (true) {
        self.eatCommentsAndSpace(&.{});
        if (self.eatToken(.flow_map_end, &.{})) |close| break close;
        const key = self.token_it.pos;
        const key_token = self.token_it.next() orelse return error.UnexpectedEof;
        switch (key_token.id) {
            .literal, .single_quoted, .double_quoted => {},
            else => return error.MalformedYaml,
        }
        _ = try self.expectToken(.map_value_ind, &.{});
        const value_index = try self.value(gpa);
        if (value_index == .none) self.token_it.seekBy(-1);
        try entries.append(gpa, .{ .key = key, .maybe_node = value_index });
        self.eatCommentsAndSpace(&.{});
        if (self.eatToken(.flow_map_end, &.{})) |close| break close;
        _ = try self.expectToken(.comma, &.{});
    };

    try self.extra.ensureUnusedCapacity(gpa, entries.items.len * 2 + 1);
    const extra_index = self.addExtraAssumeCapacity(Map{ .map_len = @intCast(entries.items.len) });
    for (entries.items) |entry| _ = self.addExtraAssumeCapacity(entry);
    self.nodes.set(index, .{
        .tag = .map_many,
        .scope = .{ .start = start, .end = end },
        .data = .{ .extra = @fromBackingInt(@intCast(extra_index)) },
    });
    return @as(Node.Index, @fromBackingInt(@intCast(index))).toOptional();
}

fn mappingValue(self: *Parser, gpa: Allocator, key: Token.Index) ParseError!Node.OptionalIndex {
    self.eatCommentsAndSpace(&.{});
    const next = self.token_it.peek() orelse return error.UnexpectedEof;
    const key_location = self.tokens.items(.line_col)[@backingInt(key)];
    const value_location = self.tokens.items(.line_col)[@backingInt(self.token_it.pos)];
    if (next.id == .eof or next.id == .doc_start or next.id == .doc_end) return .none;
    if (value_location.line > key_location.line and value_location.col <= key_location.col and next.id != .seq_item_ind) return .none;

    const result = try self.value(gpa);
    if (result == .none) return error.MalformedYaml;
    return result;
}
