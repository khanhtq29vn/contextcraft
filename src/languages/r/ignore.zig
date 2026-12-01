//! Default exclusions for R dependencies and generated files.

pub const patterns =
    \\**/renv/library/
    \\**/renv/staging/
    \\**/renv.lock
    \\**/packrat/lib/
    \\**/*.rds
    \\**/*.RData
    \\**/*.rda
    \\**/.Rhistory
    \\**/.Rproj.user/
;
