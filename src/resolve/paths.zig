const std = @import("std");
const Context = @import("Context.zig");
const Ref = @import("../analysis/references.zig").ModuleImport;
const path = @import("../repo/path.zig");
const glob = @import("../repo/glob.zig").matches;
const decodePath = @import("text.zig").decodePath;

pub fn base(c: *Context, ref: Ref) !?[]const u8 {
    const name = ref.name;
    const directory = path.directory(c.sources[c.importer].path);
    var value = name;
    if (std.mem.indexOfAny(u8, value, "?#")) |end| value = value[0..end];
    if (value.len == 0) {
        try c.add(c.importer);

        return null;
    }

    value = try decodePath(c.scratch, value) orelse return null;
    if (value[0] == '/') {
        value = value[1..];
    }

    return try path.rootPath(c.scratch, if (ref.repository_relative) "" else if (name[0] == '/') c.projectRoot() else directory, value);
}

pub fn resolve(c: *Context, ref: Ref) !bool {
    const candidate = try base(c, ref) orelse return false;
    if (ref.mode == .glob) {
        for (c.sources, 0..) |file, id| {
            if (glob(candidate, file.path)) try c.add(id);
        }
    } else {
        _ = try c.exact(candidate);
    }

    return false;
}

/// Remote asset locations cannot refer to a repository file.
pub fn isRemote(name: []const u8) bool {
    return std.mem.startsWith(u8, name, "//") or std.mem.indexOf(u8, name, "://") != null or
        std.mem.startsWith(u8, name, "data:") or std.mem.startsWith(u8, name, "mailto:");
}
