//! Node dependencies and Astro generated state.
pub const patterns = @import("../javascript/ignore.zig").patterns ++ "\n" ++
    \\**/.astro/
;
