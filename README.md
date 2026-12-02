<div align="center">
  <a href="https://khanhtq29vn.github.io/contextcraft/">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/khanhtq29vn/contextcraft/refs/heads/main/logos/contextcraft-logo-dark.svg">
      <img src="https://raw.githubusercontent.com/khanhtq29vn/contextcraft/refs/heads/main/logos/contextcraft-logo-light.svg" alt="ContextCraft" width="420">
    </picture>
  </a>

  <p><strong>Ranked repository context for LLMs, within an exact token budget.</strong></p>

  <p>
    <a href="https://github.com/khanhtq29vn/contextcraft/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/khanhtq29vn/contextcraft/ci.yml?branch=main&amp;label=CI&amp;logo=github" alt="CI status"></a>
    <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-16618b" alt="MIT license"></a>
  </p>

  <p>
    <a href="https://khanhtq29vn.github.io/contextcraft/docs/"><strong>Documentation</strong></a> ·
    <a href="https://github.com/khanhtq29vn/contextcraft/releases">Releases</a> ·
    <a href="#packages">Packages</a>
  </p>
</div>

ContextCraft ranks repository files by task relevance and dependencies, then
selects full source, outlines, or paths to fit a token budget. The Zig engine
powers a native CLI and typed Python SDK, with Markdown, JSON, and XML output.

## Packages

| Package                                                                  | Distribution                                                                                                                                | Description                                                     |
| ------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------- |
| [ContextCraft CLI](https://github.com/khanhtq29vn/contextcraft/releases) | [![GitHub release](https://img.shields.io/github/v/release/khanhtq29vn/contextcraft)](https://github.com/khanhtq29vn/contextcraft/releases) | Native CLI binaries for Linux, macOS, and Windows               |
| [contextcraft-ai](python/README.md)                                      | [![PyPI](https://img.shields.io/pypi/v/contextcraft-ai.svg)](https://pypi.org/project/contextcraft-ai/)                                     | Typed Python SDK with an optional Click CLI                     |
| [Zig library](src/root.zig)                                              | [Source](build.zig.zon)                                                                                                                     | Repository analysis, dependency ranking, and context generation |

See the [CLI quick start](https://khanhtq29vn.github.io/contextcraft/docs/getting-started/quickstart/)
or [Python guide](https://khanhtq29vn.github.io/contextcraft/docs/python/quickstart/)
to generate your first context.

## License

Licensed under the [MIT License](https://github.com/khanhtq29vn/contextcraft/blob/main/LICENSE).

[Contributing](CONTRIBUTING.md) · [Code of conduct](CODE_OF_CONDUCT.md) · [Security policy](SECURITY.md) ·
[Changelog](CHANGELOG.md)
