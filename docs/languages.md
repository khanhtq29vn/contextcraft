---
title: Language support
description: File detection, outlines, local references, and project metadata for every supported language.
---

# Language support

Language support has separate parts. **Outlines** describe which source structure
can be retained at reduced detail. **Local references** identify supported imports,
links, or symbols. **Project metadata** supplies roots and visibility for resolving
those references within the scanned inputs.

A supported reference form does not guarantee a resolved dependency. The target
must be present, and its path or name must be statically understood.

## Capability table

The files column lists registered extensions and exact filenames. The outline
column describes captured structure, rather than promising compiler-equivalent
understanding of every construct.

| Language | Recognized files | Outlines | Local references | Project metadata |
| -------- | ---------------- | -------- | ---------------- | ---------------- |

<!-- language-table -->

## Detection and fallback

Known filename rules and interpreter shebangs can identify extensionless scripts.
The Python SDK's `Input.language` overrides automatic detection for that input.
Markdown's inline grammar is an internal helper, not a separate file language.

Readable unsupported files still have `FULL` source and `TREE` available. Binary,
invalid UTF-8, oversized, and suppressed sensitive inputs stay path-only. The
budget can reduce detail or shorten the path listing. See
[read the result](/docs/getting-started/output/).

## Resolution limits

References are static evidence of a local dependency. ContextCraft does not fetch
external packages, execute build scripts, or reproduce runtime loading. Computed
imports, unknown build conditions, and generated files can leave references
unresolved. The Python SDK exposes resolution outcomes through
[analysis metadata](/docs/python/reuse-analysis/#inspect-files-and-dependencies).

Detection comes from the
[language registry](https://github.com/khanhtq29vn/contextcraft/blob/main/src/languages/registry.zig).
Capability descriptions are reviewed against the
[language handlers](https://github.com/khanhtq29vn/contextcraft/tree/main/src/languages).
