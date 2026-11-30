const std = @import("std");
const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const symbols = @import("../../resolve/symbols.zig");

pub const policy: @import("../../resolve/Candidates.zig").Policy = .{ .cardinality = .multiple };

pub fn resolve(c: *Context, ref: Ref) !bool {
    if (std.mem.startsWith(u8, ref.name, "global::")) {
        var absolute = ref;
        absolute.name = ref.name[8..];
        try symbols.resolve(c, absolute, false);
        return false;
    }

    var scoped = ref;
    var scope = ref.scope;
    while (scope.len > 0) {
        scoped.name = try std.fmt.allocPrint(c.scratch, "{s}.{s}", .{ scope, ref.name });
        try symbols.resolve(c, scoped, false);
        if (c.candidates.items.len > 0) return false;
        const dot = std.mem.lastIndexOfScalar(u8, scope, '.') orelse break;
        scope = scope[0..dot];
    }

    try symbols.resolve(c, ref, false);
    if (c.candidates.items.len > 0 or !ref.usage) return false;

    if (c.lookup.csharp.imports.get(c.importer)) |imports| {
        for (imports.items) |using| try imported(c, ref, using.*);
    }
    for (c.lookup.csharp.globals.items) |using| {
        if (using.file != c.importer and c.visible(using.file)) try imported(c, ref, using.reference.*);
    }

    return false;
}

fn imported(c: *Context, ref: Ref, using: Ref) !void {
    if (!using.global and using.scope.len > 0 and !within(using.scope, ref.scope)) return;
    var candidate = ref;
    if (using.alias) |alias| {
        if (!within(alias, ref.name)) return;
        candidate.name = try std.fmt.allocPrint(c.scratch, "{s}{s}", .{ using.name, ref.name[alias.len..] });
    } else {
        candidate.name = try std.fmt.allocPrint(c.scratch, "{s}.{s}", .{ using.name, ref.name });
    }
    if (std.mem.startsWith(u8, candidate.name, "global::")) {
        candidate.name = candidate.name[8..];
        try symbols.resolve(c, candidate, false);
        return;
    }
    try symbols.resolve(c, candidate, false);
    if (using.scope.len > 0) {
        candidate.name = try std.fmt.allocPrint(c.scratch, "{s}.{s}", .{ using.scope, candidate.name });
        try symbols.resolve(c, candidate, false);
    }
}

fn within(prefix: []const u8, name: []const u8) bool {
    return std.mem.eql(u8, prefix, name) or (name.len > prefix.len and std.mem.startsWith(u8, name, prefix) and name[prefix.len] == '.');
}
