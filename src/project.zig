//! Static project metadata. Manifests and build scripts are never executed.

pub const Model = @import("project/Model.zig");
pub const discover = @import("project/discover.zig").discover;

pub const Project = Model.Project;
pub const Target = Model.Target;
pub const Dependency = Model.Dependency;
pub const Workspace = Model.Workspace;
