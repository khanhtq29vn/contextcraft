import { defineConfig } from "oxlint";

export default defineConfig({
  plugins: ["typescript", "unicorn", "oxc", "react", "jsx-a11y"],
  categories: { correctness: "error" },
  env: { browser: true, node: true },
  rules: {
    "no-debugger": "error",
    // Scrollable code and table regions need keyboard focus.
    "jsx-a11y/no-noninteractive-tabindex": ["error", { tags: ["pre", "section"] }],
  },
  ignorePatterns: [
    "node_modules/**",
    "dist/**",
    ".waku/**",
    "src/pages.gen.ts",
    "content/api-references/**",
  ],
});
