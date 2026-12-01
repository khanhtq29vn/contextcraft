/// <reference types="vite/client" />

declare module "*.md" {
  import type { MDXContent } from "mdx/types";
  export const metadata: { title: string; description: string };
  export const toc: { id: string; title: string; depth: number }[];
  const Content: MDXContent;
  export default Content;
}
