import { defineConfig } from "oxlint";

export default defineConfig({
  plugins: ["typescript", "unicorn", "oxc"],
  categories: { correctness: "error" },
  rules: { "no-debugger": "error" },
  ignorePatterns: [
    "docs/**",
    "**/node_modules/**",
    "**/dist/**",
    ".venv*/**",
    ".zig-cache/**",
    "zig-out/**",
    "zig-pkg/**",
    "pkg/grammars/sources/**",
  ],
});
