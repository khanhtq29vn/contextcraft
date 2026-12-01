import rehypeComfit from "@comfit/rehype";
import mdx from "@mdx-js/rollup";
import rehypeSlug from "rehype-slug";
import rehypeKatex from "rehype-katex";
import { defListHastHandlers, remarkDefinitionList } from "remark-definition-list";
import remarkMath from "remark-math";
import remarkFrontmatter from "remark-frontmatter";
import remarkGfm from "remark-gfm";
import remarkMdxFrontmatter from "remark-mdx-frontmatter";
import { defineConfig } from "waku/config";
import rehypeToc from "./plugins/rehype-toc";
import rehypeAlert from "./plugins/rehype-alert";
import rehypeCodeBlock from "./plugins/rehype-code-block";
import rehypeCodeTabs from "./plugins/rehype-code-tabs";
import rehypeFigure from "./plugins/rehype-figure";

const basePath = process.env.DOCS_BASE_PATH || "/";
const siteUrl = process.env.DOCS_SITE_URL || "https://khanhtq29vn.github.io";

export default defineConfig({
  basePath,
  vite: {
    environments: {
      rsc: { resolve: { external: ["takumi-js"] }, optimizeDeps: { exclude: ["takumi-js"] } },
    },
    optimizeDeps: { exclude: ["takumi-js"] },
    css: { transformer: "lightningcss", lightningcss: { drafts: { customMedia: true } } },
    define: {
      "import.meta.env.DOCS_BASE_PATH": JSON.stringify(basePath),
      "import.meta.env.DOCS_SITE_URL": JSON.stringify(siteUrl),
    },
    resolve: { tsconfigPaths: true },
    plugins: [
      mdx({
        include: /\.md$/,
        format: "mdx",
        mdxExtensions: [".md"],
        remarkPlugins: [
          remarkGfm,
          remarkFrontmatter,
          [
            remarkMdxFrontmatter,
            {
              name: "metadata",
            },
          ],
          remarkMath,
          remarkDefinitionList,
        ],
        remarkRehypeOptions: { handlers: defListHastHandlers },
        rehypePlugins: [
          rehypeAlert,
          rehypeFigure,
          rehypeKatex,
          rehypeSlug,
          rehypeToc,
          [
            rehypeComfit,
            {
              classPrefix: "syntax-",
            },
          ],
          rehypeCodeBlock,
          rehypeCodeTabs,
        ],
      }),
    ],
  },
});
