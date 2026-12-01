const std = @import("std");
const Context = @import("../../resolve/Context.zig");
const Ref = @import("../../analysis/references.zig").ModuleImport;
const path = @import("../../repo/path.zig");
const text = @import("../../resolve/text.zig");

const prefix = text.prefix;
const replace = text.replace;
const capture = text.capture;
const substitute = text.substitute;

pub const policy: @import("../../resolve/Candidates.zig").Policy = .{ .relative_modules = true };

pub fn resolve(c: *Context, ref: Ref) !bool {
    if (std.mem.startsWith(u8, ref.name, "node:") or std.mem.startsWith(u8, ref.name, "bun:")) return true;

    const name = if (std.mem.indexOfAny(u8, ref.name, "?")) |end| ref.name[0..end] else ref.name;
    if (name.len == 0) return false;
    if (std.mem.startsWith(u8, name, ".") or std.mem.startsWith(u8, name, "/")) {
        const base = try path.normalize(c.scratch, if (name[0] == '/') c.projectRoot() else path.directory(c.sources[c.importer].path), std.mem.trimStart(u8, name, "/")) orelse return false;
        _ = try jsProbe(c, base, ref.typed);

        return false;
    }

    if (c.project()) |project| {
        for (project.mappings) |mapping| if (capture(mapping.pattern, name)) |suffix| {
            for (mapping.targets) |target| if (try jsProbe(c, try substitute(c.scratch, target, suffix), ref.typed)) return false;
        };

        for (project.exports) |entry| if (capture(entry.name, name)) |suffix| for (entry.targets) |target| {
            if (try jsProbe(c, try substitute(c.scratch, target, suffix), ref.typed)) return false;
        };

        for (project.source_roots) |root| if (try path.normalize(c.scratch, root, name)) |base| if (try jsProbe(c, base, ref.typed)) return false;
    }

    for (c.model.projects, 0..) |project, project_id| {
        if (project.kind != .javascript) continue;
        var package_name = project.name;
        var local = c.sameWorkspace(project_id);
        if (c.project()) |own| for (own.dependencies) |dep| {
            if (!dep.local or !std.mem.eql(u8, dep.root, project.root) or !prefix(dep.alias, name, '/')) continue;
            package_name = dep.alias;
            local = true;
        };

        if (!local or !prefix(package_name, name, '/')) continue;
        const suffix = std.mem.trimStart(u8, name[package_name.len..], "/");
        const exported = if (suffix.len == 0) "." else try std.fmt.allocPrint(c.scratch, "./{s}", .{suffix});
        if (project.exports_declared) {
            for (project.exports) |entry| if (capture(entry.name, exported)) |matched| {
                if ((entry.condition == .require and !ref.commonjs) or (entry.condition == .import and ref.commonjs) or (entry.condition == .types and !ref.typed)) continue;

                for (entry.targets) |target| if (try jsProbe(c, try substitute(c.scratch, target, matched), ref.typed)) return false;
            };

            return true;
        }

        if (suffix.len > 0) {
            if (try path.normalize(c.scratch, project.root, suffix)) |base| _ = try jsProbe(c, base, ref.typed);
        } else {
            for (project.entry_points) |entry| if (try jsProbe(c, entry, ref.typed)) return false;
            if (try path.normalize(c.scratch, project.root, "index")) |base| _ = try jsProbe(c, base, ref.typed);
        }

        return false;
    }

    return true;
}

fn jsProbe(c: *Context, base: []const u8, typed: bool) !bool {
    // TypeScript commonly writes the emitted JS extension in source imports.
    const extension = std.fs.path.extension(base);
    if (typed and (std.mem.eql(u8, extension, ".js") or std.mem.eql(u8, extension, ".jsx"))) {
        if (try c.probe(base[0 .. base.len - extension.len], &.{ ".ts", ".tsx", ".d.ts" }, &.{})) return true;
    }

    const extensions: []const []const u8 = if (typed) &.{ ".ts", ".tsx", ".d.ts", ".js", ".jsx", ".mjs", ".cjs", ".mts", ".cts", ".json", ".vue", ".svelte", ".astro" } else &.{ ".js", ".jsx", ".mjs", ".cjs", ".json", ".ts", ".tsx", ".vue", ".svelte", ".astro" };
    if (try c.probe(base, extensions, &.{})) return true;

    for (c.model.projects) |project| {
        if (project.kind != .javascript or !std.mem.eql(u8, project.root, base)) continue;

        for (project.entry_points) |entry| {
            // Probe files directly: package entry points can refer back to '.'.
            if (try c.probe(entry, extensions, &.{ "index.ts", "index.js" })) return true;
        }
    }

    return c.probe(base, &.{}, if (typed) &.{ "index.ts", "index.tsx", "index.js", "index.jsx", "index.mjs" } else &.{ "index.js", "index.jsx", "index.mjs", "index.ts", "index.tsx" });
}
