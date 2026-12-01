# Documentation design

Use Docskit's documentation UI directly, following Comfit's migration. Preserve
its styles, shared components,
Lucide icons, navigation, search, theme control, code blocks, alerts, tabs, and
page outline. Do not replace these with similar-looking custom implementations.

ContextCraft-specific changes belong in the homepage, authored content, generated
Python API, branding, navigation data, site metadata, and deployment paths. The
homepage explains scanning, parsing, ranking, and budget allocation with one
sample repository. It leads with the CLI and offers Python as a second entry.

Docskit supplies shared components, Markdown transforms, styles, documentation
layout, and search. Configure these through `docskit.config.ts` and import public
components from `@pinanek/docskit`. The homepage uses its accent links and shared
code blocks. Its repository story is specific to ContextCraft: a focus request changes file relevance, detail
selection, and the final copyable artifact. Story layout lives in
`repository-story.module.css`, with a scroll-driven selection view on desktop. Do not override shared copy-button
styles. Mobile and reduced-motion layouts show chapter examples inline.
Keep Docskit and Comfit's MIT attribution in the third-party notices.
