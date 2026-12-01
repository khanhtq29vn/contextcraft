const std = @import("std");
const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const symbols = @import("../../resolve/symbols.zig");

pub fn resolve(c: *Context, ref: Ref) !bool {
    var reference = ref;
    if (std.mem.startsWith(u8, reference.name, "_root_.")) {
        reference.name = reference.name[7..];
        try find(c, reference);
        return false;
    }

    // Search lexical packages without accepting an unrelated package as a symbol.
    var scope = ref.scope;
    while (scope.len > 0) {
        reference.name = try std.fmt.allocPrint(c.scratch, "{s}.{s}", .{ scope, ref.name });
        try find(c, reference);
        if (c.candidates.items.len > 0) return false;
        const dot = std.mem.lastIndexOfScalar(u8, scope, '.') orelse break;
        scope = scope[0..dot];
    }

    try find(c, ref);
    return false;
}

fn find(c: *Context, ref: Ref) !void {
    try symbols.resolve(c, ref, false);
    if (ref.mode != .namespace or ref.members.len == 0) return;
    var count: usize = 0;

    for (c.candidates.items) |id| {
        var included = false;
        for (c.sources[id].definitions) |definition| {
            if (definition.kind == .namespace or !std.mem.startsWith(u8, definition.name, ref.name) or definition.name.len <= ref.name.len or definition.name[ref.name.len] != '.') continue;
            const suffix = definition.name[ref.name.len + 1 ..];
            const end = std.mem.indexOfScalar(u8, suffix, '.') orelse suffix.len;
            var excluded = false;
            for (ref.members) |name| if (std.mem.eql(u8, suffix[0..end], name)) {
                excluded = true;
                break;
            };
            if (!excluded) {
                included = true;
                break;
            }
        }
        if (included) {
            c.candidates.items[count] = id;
            count += 1;
        } else c.seen[id] = false;
    }
    c.candidates.items.len = count;
}
