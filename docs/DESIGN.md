# Documentation design

Use Comfit's documentation UI directly. Preserve its styles, shared components,
Lucide icons, navigation, search, theme control, code blocks, alerts, tabs, and
page outline. Do not replace these with similar-looking custom implementations.

ContextCraft-specific changes belong in the homepage, authored content, generated
Python API, branding, navigation data, site metadata, and deployment paths. The
homepage explains scanning, parsing, ranking, and budget allocation with one
sample repository. It leads with the CLI and offers Python as a second entry.

Shared components live in `src/components/`, Markdown components in `src/mdx/`,
and documentation and search features in `src/features/`. Their styles remain in
Comfit's CSS modules and `src/styles/`. The homepage uses Comfit’s accent links and shared code blocks. Its repository
story is specific to ContextCraft: a focus request changes file relevance, detail
selection, and the final copyable artifact. Story layout lives in
`repository-story.module.css`, with a scroll-driven selection view on desktop. Do not override shared copy-button
styles. Mobile and reduced-motion layouts show chapter examples inline.
Keep Comfit's MIT attribution in the third-party notices.
