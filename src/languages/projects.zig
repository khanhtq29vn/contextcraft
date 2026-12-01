//! Project provider registration. Compatibility rules belong to each provider.

const Model = @import("../project/Model.zig");
const Id = @import("registry.zig").Id;

pub const providers = .{
    .{ .kind = Model.Kind.powershell, .handler = @import("powershell/project.zig") },
    .{ .kind = Model.Kind.nix, .handler = @import("nix/project.zig") },
    .{ .kind = Model.Kind.dart, .handler = @import("dart/project.zig") },
    .{ .kind = Model.Kind.python, .handler = @import("python/project.zig") },
    .{ .kind = Model.Kind.go, .handler = @import("go/project.zig") },
    .{ .kind = Model.Kind.composer, .handler = @import("php/project.zig") },
    .{ .kind = Model.Kind.jvm, .handler = @import("jvm/project.zig") },
    .{ .kind = Model.Kind.dotnet, .handler = @import("csharp/project.zig") },
    .{ .kind = Model.Kind.mix, .handler = @import("elixir/project.zig") },
    .{ .kind = Model.Kind.ruby, .handler = @import("ruby/project.zig") },
    .{ .kind = Model.Kind.lua, .handler = @import("lua/project.zig") },
    .{ .kind = Model.Kind.r, .handler = @import("r/project.zig") },
    .{ .kind = Model.Kind.protobuf, .handler = @import("protobuf/project.zig") },
    .{ .kind = Model.Kind.cmake, .handler = @import("cmake/project.zig") },
    .{ .kind = Model.Kind.make, .handler = @import("make/project.zig") },
    .{ .kind = Model.Kind.just, .handler = @import("just/project.zig") },
    .{ .kind = Model.Kind.infrastructure, .handler = @import("yaml/project.zig") },
    .{ .kind = Model.Kind.terraform, .handler = @import("hcl/project.zig") },
};

const specialized = .{
    .{ .kind = Model.Kind.cargo, .handler = @import("rust/project.zig") },
    .{ .kind = Model.Kind.swift, .handler = @import("swift/project.zig") },
    .{ .kind = Model.Kind.zig, .handler = @import("zig/project.zig") },
    .{ .kind = Model.Kind.javascript, .handler = @import("javascript/project.zig") },
};

const language_masks = blk: {
    if (@typeInfo(Id).@"enum".field_names.len > 64) @compileError("Project language masks need a wider integer");

    var result: [@typeInfo(Model.Kind).@"enum".field_names.len]u64 = @splat(0);

    for (specialized ++ providers) |provider| {
        for (provider.handler.supported_languages) |id| {
            result[@backingInt(provider.kind)] |= @as(u64, 1) << @intCast(@backingInt(id));
        }
    }

    break :blk result;
};

pub fn compatible(kind: Model.Kind, language: ?Id) bool {
    const id = language orelse return false;

    return language_masks[@backingInt(kind)] & (@as(u64, 1) << @intCast(@backingInt(id))) != 0;
}
