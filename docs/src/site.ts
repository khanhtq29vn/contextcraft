export const site = {
  name: "ContextCraft",
  title: "ContextCraft — Give your model the code that matters",
  description:
    "Rank your repository by relevance and dependencies, then fit the useful source into an exact token budget. A Zig engine, native CLI, and typed Python SDK.",
  url: import.meta.env.DOCS_SITE_URL as string,
  image: "/og.png",
  imageAlt: "ContextCraft. Give your model the code that matters. Native CLI and Python SDK.",
  repository: "https://github.com/khanhtq29vn/contextcraft",
  releases: "https://github.com/khanhtq29vn/contextcraft/releases",
  basePath: import.meta.env.DOCS_BASE_PATH as string,
} as const;

export function url(path: string): string {
  if (!path.startsWith("/") || path.startsWith("//")) return path;
  return site.basePath.replace(/\/$/, "") + path;
}
