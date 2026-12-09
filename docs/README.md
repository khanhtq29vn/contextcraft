# Documentation site

The site uses [Docskit](https://github.com/pinanek/docskit), following
[Comfit’s migration](https://github.com/pinanek/comfit/tree/main/docs).
Docskit owns routing, the documentation layout, Markdown processing, search,
fonts, themes, and social images. ContextCraft supplies its branding, navigation,
homepage, logos page, guides, and generated Python API reference.

## Development

Use Node 26, pnpm 12.23.0, uv, and Python 3.12. Run commands from the repository root:

```sh
pnpm install --frozen-lockfile
pnpm dev
pnpm check
pnpm lint
pnpm fmt-check
pnpm build
```

Development, type checking, and production builds refresh the Python API pages
and language-support table, copy canonical assets from `logos/`, and copy the
Docskit and font licenses into the public assets directory. Fonts are self-hosted
by Docskit, and Comfit highlights code blocks during the site build.

Python generation uses a separate `.venv-docs` environment with only the locked
`docs` dependency group. It statically loads `python/contextcraft` through Griffe,
so it needs neither the native library nor a Zig compiler. Zig API reference
generation is outside this site.

## Source layout

- `docskit.config.ts` defines site identity, branding, navigation, and custom routes.
- `navigation.ts` contains guide groups and navigation from the generated API manifest.
- `content/` contains authored guides and generated reference pages.
- `src/features/home/` contains the homepage and its repository example.
- `src/components/logos.tsx` contains the SVG download page.
- `src/site.ts` contains project metadata shared by the configuration and homepage.
- `public/schemas/context.schema.json` describes serialized JSON artifacts.
- `.docskit/` contains the generated application and is ignored by Git.

Project pages use `@pinanek/docskit/link` for navigation,
`@pinanek/docskit/metadata` for metadata, and the component map from
`@pinanek/docskit/mdx` for code panels, tabs, images, and asset links. Keep shared
UI in the dependency and project-specific Solid pages in `src/`.

The site supplies its own code tabs through Docskit's component override.
Inactive panels stay mounted for prerendering and search.

Edit Python sources rather than `content/api-references/python/` or
`content/api-references/manifest.json`, which `generate_api.py` produces with
griffe2md. `languages.md` is the language-page template, and `languages.json`
contains reviewed capability descriptions. `generate_languages.py` reads detection
rules from `src/languages/registry.zig` and writes `content/reference/languages.md`.
Missing or extra public language entries fail generation.

Each authored page needs `title` and `description` in YAML frontmatter. Use
public page paths with a trailing slash, such as `/docs/guides/focus/`, without
the deployment prefix. Docskit adds the configured base path and resolves
relative Markdown links. Asset links keep their file extensions.

The Markdown pipeline supports GitHub-style alerts, image captions from image
titles, code-fence titles, math, definition lists, and `<CodeTabs>` containing
labeled `<CodeTab>` blocks. Code metadata and the table of contents are computed
at build time.

The homepage uses a synthetic Python repository analyzed by ContextCraft. Its
stored scores, tiers, and copyable JSON artifact come from an actual 560-token
request. On larger screens, the example follows scroll position beside four
chapters. Mobile and reduced-motion layouts show each chapter’s example inline.

Oxlint checks JavaScript, TypeScript, and JSX accessibility rules.
Oxfmt formats JavaScript, TypeScript, CSS, Markdown, JSON, and YAML through
`pnpm fmt`. Both tools skip generated files.

## Build and deployment

`pnpm build` produces the static site in `docs/dist/`, including the Pagefind
index, social image, sitemap, and Markdown exports. Deploy that directory.
Search requires a production build. Preview it with `pnpm --dir docs start`.

`DOCS_BASE_PATH` defaults to `/` for local development and `DOCS_SITE_URL` defaults
to `https://khanhtq29vn.github.io`. The
[documentation checks](../.github/workflows/check-docs.yml) build the site with
`/contextcraft/` on pushes to `main` and pull requests targeting it.

When Release Please creates a stable release, [Publish docs](../.github/workflows/publish-docs.yml)
builds from the release tag, attaches `contextcraft-docs-<version>.tgz` to the
GitHub release, and deploys that archive to GitHub Pages. Documentation changes
on `main` go live with the next stable release. To build and deploy docs for a
published stable tag, run **Publish docs** from `main` in the Actions tab. To
redeploy an existing archive, run [Deploy docs](../.github/workflows/deploy-docs.yml)
from `main` with the release tag. Set the Pages source to **GitHub Actions** in
repository settings.

Keep `.docskit/`, `dist/`, `node_modules/`, copied public assets, and the separate
Python environment out of commits.
