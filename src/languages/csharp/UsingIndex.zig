//! Scratch-only using directives. Entries borrow immutable analyzed references.

const std = @import("std");
const File = @import("../../repo/File.zig");
const ModuleImport = @import("../../analysis/references.zig").ModuleImport;

const UsingIndex = @This();
pub const GlobalUsing = struct { file: File.Id, reference: *const ModuleImport };

imports: std.AutoHashMapUnmanaged(File.Id, std.ArrayList(*const ModuleImport)) = .empty,
globals: std.ArrayList(GlobalUsing) = .empty,

pub fn collect(self: *UsingIndex, scratch: std.mem.Allocator, file: File, id: File.Id) !void {
    if (file.language != .csharp) return;

    for (file.references) |*reference| {
        if (reference.* != .module or reference.module.kind != .dotnet or reference.module.usage) continue;
        const entry = try self.imports.getOrPut(scratch, id);
        if (!entry.found_existing) entry.value_ptr.* = .empty;
        try entry.value_ptr.append(scratch, &reference.module);
        if (reference.module.global) try self.globals.append(scratch, .{ .file = id, .reference = &reference.module });
    }
}
