//! Default exclusions for JavaScript dependencies and generated files.

pub const patterns =
    \\**/node_modules/
    \\**/package-lock.json
    \\**/npm-shrinkwrap.json
    \\**/yarn.lock
    \\**/pnpm-lock.yaml
    \\**/bun.lock
    \\**/bun.lockb
    \\**/*.tsbuildinfo
    \\**/.next/
    \\**/.nuxt/
    \\**/.svelte-kit/
    \\**/.turbo/
;
