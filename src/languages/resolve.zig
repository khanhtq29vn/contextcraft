//! Static dispatch for language-specific module resolution.

const Context = @import("../resolve/Context.zig");
const Candidates = @import("../resolve/Candidates.zig");
const Id = @import("registry.zig").Id;
const Ref = @import("../analysis/references.zig").ModuleImport;

pub fn resolve(c: *Context, ref: Ref) !Candidates {
    return switch (ref.kind) {
        .dart => try resolveWith(@import("dart/resolve.zig"), c, ref),
        .powershell => try resolveWith(@import("powershell/resolve.zig"), c, ref),
        .nix => try resolveWith(@import("nix/resolve.zig"), c, ref),
        .asset => try resolveWith(@import("assets.zig"), c, ref),
        .yaml => try resolveWith(@import("yaml/resolve.zig"), c, ref),
        .cpp => try resolveWith(@import("cpp/resolve.zig"), c, ref),
        .javascript => try resolveWith(@import("javascript/resolve.zig"), c, ref),
        .python => try resolveWith(@import("python/resolve.zig"), c, ref),
        .go => try resolveWith(@import("go/resolve.zig"), c, ref),
        .lua => try resolveWith(@import("lua/resolve.zig"), c, ref),
        .ruby => try resolveWith(@import("ruby/resolve.zig"), c, ref),
        .r => try resolveWith(@import("r/resolve.zig"), c, ref),
        .css => try resolveWith(@import("css/resolve.zig"), c, ref),
        .scss => try resolveWith(@import("scss/resolve.zig"), c, ref),
        .hcl => try resolveWith(@import("hcl/resolve.zig"), c, ref),
        .cmake => try resolveWith(@import("cmake/resolve.zig"), c, ref),
        .protobuf => try resolveWith(@import("protobuf/resolve.zig"), c, ref),
        .elixir => try resolveWith(@import("elixir/resolve.zig"), c, ref),
        .php => try resolveWith(@import("php/resolve.zig"), c, ref),
        .sql => try resolveWith(@import("sql/resolve.zig"), c, ref),
        .graphql => try resolveWith(@import("graphql/resolve.zig"), c, ref),
        .rst => try resolveWith(@import("rst/resolve.zig"), c, ref),
        .make => try resolveWith(@import("make/resolve.zig"), c, ref),
        .just => try resolveWith(@import("just/resolve.zig"), c, ref),
        .jvm => try resolveWith(@import("jvm/resolve.zig"), c, ref),
        .dotnet => try resolveWith(@import("csharp/resolve.zig"), c, ref),
        else => try resolveWith(@import("../resolve/paths.zig"), c, ref),
    };
}

fn resolveWith(comptime language: type, c: *Context, ref: Ref) !Candidates {
    const external = if (ref.name.len == 0)
        false
    else if (@import("../resolve/paths.zig").isRemote(ref.name))
        true
    else
        try language.resolve(c, ref);
    const policy: Candidates.Policy = if (@hasDecl(language, "policy")) language.policy else .{};

    return Candidates.collect(c, ref, external, policy);
}

pub fn hasPeers(id: Id) bool {
    return @import("registry.zig").get(id).directory_peers;
}

pub fn peers(c: *Context) !void {
    switch (c.sources[c.importer].language orelse return) {
        .go => try @import("go/resolve.zig").peers(c),
        .hcl => try @import("hcl/resolve.zig").peers(c),
        else => {},
    }
}
