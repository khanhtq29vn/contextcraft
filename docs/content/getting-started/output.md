---
title: Read the result
description: Learn what the four fidelity tiers retain and how to read an artifact.
---

# Read the result

ContextCraft varies each file's detail according to relevance and token cost.
The resulting artifact includes a path listing and selected content, with framing
that depends on the output format.

| Tier | Retained detail                                    |
| ---- | -------------------------------------------------- |
| FULL | Complete loaded source after secret protection     |
| SKEL | Declarations, structural extras, and documentation |
| SIGS | Compact declaration outlines                       |
| TREE | A path entry, when the listing budget allows       |

Outlines are for understanding a file's interface and shape, so they need not be
executable source. Unsupported languages have TREE and FULL available, while
binary, invalid UTF-8, oversized, and suppressed sensitive files remain path-only.

## Limit maximum detail

Use `--tier` to cap the available content levels:

```sh
contextcraft . --tier sigs --budget 4000 -o interfaces.md
```

The cap does not force every file into that tier. Under a tight budget, files can
remain TREE and the listing itself can be shortened.

## Read the statistics

`--stats` prints the exact token total, budget, file count, project count,
dependency edge count, and selected tier counts to stderr. It does not change
the artifact bytes and cannot be combined with `--quiet`.

The reported count covers the complete serialized artifact, including paths,
escaping, and framing, for the selected tokenizer. See
[token budgets](/docs/guides/token-budgets/) and
[output formats](/docs/guides/output-formats/).

Continue with [choose files](/docs/guides/files/) to control discovery, or use
[output schemas](/docs/reference/output-schemas/) when integrating with a tool.
