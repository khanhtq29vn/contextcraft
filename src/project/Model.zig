//! Project metadata is owned by Analysis. Source slices share its arena.

const File = @import("../repo/File.zig");

pub const Kind = enum { cargo, swift, zig, javascript, python, go, jvm, dotnet, composer, mix, ruby, lua, r, terraform, cmake, make, just, protobuf, infrastructure, dart, powershell, nix };
pub const TargetKind = enum { library, executable, test_target, build };

pub const Dependency = struct { alias: []const u8, root: []const u8 = "", local: bool = true, usage: enum { normal, development, build } = .normal };
pub const TargetDependency = struct { name: []const u8, package: ?[]const u8 = null };
pub const Target = struct {
    /// Xcode target identity. Other build systems resolve targets by name.
    id: ?[]const u8 = null,
    name: []const u8,
    kind: TargetKind,
    root: []const u8,
    root_file: ?File.Id = null,
    files: []const File.Id = &.{},
    dependencies: []const TargetDependency = &.{},
};

pub const Product = struct { name: []const u8, targets: []const []const u8 };

/// Mapping patterns may contain one '*'. Targets are repository-relative and
/// owned by Analysis. Configuration readers resolve their own base directories.
pub const Mapping = struct { pattern: []const u8, targets: []const []const u8 };
pub const Export = struct { name: []const u8, targets: []const []const u8, condition: enum { all, import, require, types } = .all };

pub const Project = struct {
    kind: Kind,
    root: []const u8,
    name: []const u8,
    manifest: File.Id,
    targets: []Target = &.{},
    dependencies: []const Dependency = &.{},
    products: []const Product = &.{},
    source_roots: []const []const u8 = &.{},
    mappings: []const Mapping = &.{},
    exports: []const Export = &.{},
    entry_points: []const []const u8 = &.{},
    includes: []const []const u8 = &.{},
    excludes: []const []const u8 = &.{},
    workspace_patterns: []const []const u8 = &.{},
    module_name: ?[]const u8 = null,

    /// Missing/external/computed configuration is not executed or guessed.
    incomplete: bool = false,
    exports_declared: bool = false,
};

pub const Workspace = struct { root: []const u8, members: []const usize };

projects: []const Project,
workspaces: []const Workspace,

/// Nearest matching project family, or null for unowned files.
owners: []const ?usize,
