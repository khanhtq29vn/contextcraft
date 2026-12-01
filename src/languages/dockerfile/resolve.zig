//! A root Dockerfile has the conventional repository context. Nested contexts
//! need build invocation metadata and are deliberately not guessed.
const std = @import("std");
const Context = @import("../../resolve/Context.zig");
const Ref = @import("Copy.zig");
const path = @import("../../repo/path.zig");
const Pattern = @import("../../repo/PathPattern.zig");
const Rules = @import("IgnoreIndex.zig").Rules;
const Reason = @import("../../resolve/relative.zig").Reason;

pub fn resolve(c: *Context, ref: Ref) !Reason {
    if (c.sources[c.importer].language != .dockerfile or path.directory(c.sources[c.importer].path).len != 0) return .project_metadata_required;
    const rules = c.lookup.docker.entries.get(c.importer) orelse Rules{};
    if (!rules.available) return .project_metadata_required;
    const name = try path.rootPath(c.scratch, "", ref.name) orelse return .outside_repository;
    const pattern = try Pattern.init(c.scratch, name);
    var exclusions: std.ArrayList(Pattern) = .empty;
    for (ref.excludes) |raw| {
        const normalized = try path.rootPath(c.scratch, "", std.mem.trim(u8, raw, "/")) orelse return .outside_repository;
        try exclusions.append(c.scratch, try Pattern.init(c.scratch, normalized));
    }
    for (c.sources, 0..) |file, id| {
        if (file.source == null or !pattern.matchesAncestor(file.path) or rules.excludes(file.path)) continue;
        var excluded = false;
        for (exclusions.items) |*exclusion| excluded = excluded or exclusion.matchesAncestor(file.path);
        if (!excluded) try c.add(id);
    }
    return .missing_file;
}
