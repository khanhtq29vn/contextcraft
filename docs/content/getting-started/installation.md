---
title: Installation
description: Install the native CLI or add the Python SDK to your project.
---

# Installation

Choose a native binary for the CLI alone, or install the Python package for both
the CLI and SDK. Installed wheels include the native code and tokenizer tables.

## Native CLI

Download the archive for your platform from
[GitHub Releases](https://github.com/khanhtq29vn/contextcraft/releases), extract it,
and put `contextcraft` or `contextcraft.exe` on your `PATH`.

Release archives cover x86-64 and ARM64 on Linux, macOS, and Windows. Linux CLI
binaries use static musl linking, and macOS builds target version 13 or later.
The release's `SHA256SUMS` file lists the archive checksums.

```sh
contextcraft --version
contextcraft --help
```

## Python CLI

With [uv](https://docs.astral.sh/uv/), install the command as a tool:

```sh
uv tool install 'contextcraft-ai[cli]'
contextcraft --version
```

To run without installing a persistent tool environment:

```sh
uvx --from 'contextcraft-ai[cli]' contextcraft . --budget 8000 -o context.md
```

The package requires Python 3.10 or newer. The `cli` extra installs Click, and
`python -m contextcraft` runs the same Python interface as `contextcraft`.
Both use the native Zig library for analysis and generation.

## Python SDK

Add the SDK with uv or pip:

<CodeTabs label="Python package manager">
<CodeTab label="uv">

```sh
uv add contextcraft-ai
```

</CodeTab>
<CodeTab label="pip">

```sh
python -m pip install contextcraft-ai
```

</CodeTab>
</CodeTabs>

> [!NOTE]
> A matching wheel needs no Zig compiler.

Building from a source distribution
requires Zig 0.17.1 and access to the pinned dependency sources. See
[Contributing](https://github.com/khanhtq29vn/contextcraft/blob/main/CONTRIBUTING.md)
for repository development commands.

Continue with [generate your first context](/docs/getting-started/quickstart/), or use the
[Python quick start](/docs/python/quickstart/) to integrate the SDK.
