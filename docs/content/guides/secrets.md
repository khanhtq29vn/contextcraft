---
title: Protect secrets
description: Configure redaction, block mode, sensitive-file suppression, and exemptions.
---

# Protect secrets

Generated output redacts potential secrets by default and keeps sensitive files,
such as `.env`, private keys, and credential stores, path-only. Detection covers
common token formats, private-key blocks, credential assignments, bearer values,
and credentials in URLs, but unfamiliar or constructed values may be missed.
Sensitive filenames are matched without regard to letter case, so `.ENV` and
`Credentials.json` receive the same protection as their lowercase forms.

## Select a mode

`--secrets` accepts `redact`, `block`, or `off`:

```sh
contextcraft . --secrets redact -o context.md
contextcraft . --secrets block -o context.md
contextcraft . --secrets off -o context.md
```

Redact mode replaces matched values with `[REDACTED]`, while block mode rejects
generation when findings exist. Off mode explicitly disables protection.

## Exempt a path

Use `--secret-allow` for a narrow path exemption:

```sh
contextcraft . --secret-allow '.env.example' -o context.md
```

An exemption bypasses both sensitive-file suppression and content scanning for
matching paths. Example files are not exempt automatically, and explicit file
inputs still receive protection unless exempted.

```json
{
  "secrets": {
    "mode": "redact",
    "allow_paths": [".env.example"]
  }
}
```

## Understand the boundary

Protection runs before ranking, rendering, and exact budgeting of the generated
view. Known patterns in paths are protected too, and outline ranges are remapped
to avoid exposing part of a matched secret through an excerpt.

Raw analysis retains original source until it is closed. Owned native source,
rendering, and metadata buffers are wiped before release, and scratch arena
payloads are wiped before reuse. Close analyses, artifacts, and engines promptly.
This does not erase caller-owned Python objects, repository files, or opaque
Tree-sitter and tokenizer allocations. Lower-level rendering APIs operate on
their supplied data. Findings contain locations and rule IDs rather than matched
values.

Review artifacts before sharing them. Report suspected bypasses privately through
the [security policy](https://github.com/khanhtq29vn/contextcraft/blob/main/SECURITY.md).
