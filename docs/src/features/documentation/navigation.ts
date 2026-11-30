import api from "../../../content/api-references/manifest.json";
export type Group = { label: string; items: Item[] };
export type Item = { label: string; href: string } | Group;
export const sections: Group[] = [
  {
    label: "Start here",
    items: [
      { label: "Overview", href: "/docs" },
      { label: "Installation", href: "/docs/getting-started/installation" },
      { label: "Generate your first context", href: "/docs/getting-started/quickstart" },
      { label: "Read the result", href: "/docs/getting-started/output" },
    ],
  },
  {
    label: "Guides",
    items: [
      { label: "Choose files", href: "/docs/guides/files" },
      { label: "Focus on a task", href: "/docs/guides/focus" },
      { label: "Set budget and detail", href: "/docs/guides/token-budgets" },
      { label: "Export context", href: "/docs/guides/output-formats" },
      { label: "Protect secrets", href: "/docs/guides/secrets" },
    ],
  },
  {
    label: "Python",
    items: [
      { label: "Quick start", href: "/docs/python/quickstart" },
      { label: "Reuse an analysis", href: "/docs/python/reuse-analysis" },
      { label: "Work with in-memory files", href: "/docs/python/in-memory-files" },
    ],
  },
  {
    label: "Reference",
    items: [
      { label: "CLI options", href: "/docs/reference/cli" },
      { label: "Configuration", href: "/docs/reference/configuration" },
      { label: "Language support", href: "/docs/reference/languages" },
      { label: "Output schemas", href: "/docs/reference/output-schemas" },
      { label: "Python API", href: "/api-references/python" },
    ],
  },
  { label: "Concepts", items: [{ label: "How it works", href: "/docs/reference/architecture" }] },
  { label: "Help", items: [{ label: "Troubleshooting", href: "/docs/guides/troubleshooting" }] },
];
export const apiSections: Group[] = [
  {
    label: "Python API",
    items: [{ label: "Overview", href: "/api-references/python" }],
  },
  {
    label: "Engine and analysis",
    items: api.filter((item) =>
      [
        "Engine",
        "Analysis",
        "Config",
        "Input",
        "Artifact",
        "TokenCounter",
        "SecretPolicy",
      ].includes(item.label),
    ),
  },
  {
    label: "Types and errors",
    items: api.filter(
      (item) =>
        ![
          "Engine",
          "Analysis",
          "Config",
          "Input",
          "Artifact",
          "TokenCounter",
          "SecretPolicy",
        ].includes(item.label),
    ),
  },
];
