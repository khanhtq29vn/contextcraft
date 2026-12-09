import { defineDocs } from "@pinanek/docskit";
import { apiSections, sections } from "./navigation.ts";
import { site } from "./src/site.ts";

export default defineDocs({
  name: site.name,
  title: site.title,
  description: site.description,
  url: process.env.DOCS_SITE_URL ?? site.url,
  basePath: process.env.DOCS_BASE_PATH ?? "/",
  repository: site.repository,
  copyright: "© 2026 ContextCraft contributors",
  logo: {
    light: "/logos/contextcraft-logo-light.svg",
    dark: "/logos/contextcraft-logo-dark.svg",
  },
  styles: ["./src/brand.css"],
  favicon: {
    light: "/logos/contextcraft-icon-light.svg",
    dark: "/logos/contextcraft-icon-dark.svg",
  },
  imageAlt: site.imageAlt,
  og: {
    title: "Give your model",
    highlight: "the code that matters.",
    description: site.description,
    footer: "Native CLI · Python SDK · Powered by Zig",
  },
  editLink: {
    pattern: `${site.repository}/edit/main/docs/content/:path`,
  },
  homepage: "./src/features/home/home.tsx",
  components: "./src/components/code-tabs.tsx",
  pages: {
    "/logos/": "./src/components/logos.tsx",
  },
  navigation: sections,
  apiNavigation: apiSections,
  footerLinks: [
    { label: "Logos", href: "/logos/", icon: "Images" },
    { label: "MIT License", href: `${site.repository}/blob/main/LICENSE`, icon: "Scale" },
    { label: "GitHub", href: site.repository, icon: "github" },
  ],
});
