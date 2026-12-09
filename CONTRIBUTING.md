# Contributing to ContextCraft

Bug reports, documentation fixes, and changes to language support, the Zig engine,
or the Python SDK are welcome. Participation follows the [Code of Conduct](CODE_OF_CONDUCT.md).

## Report a bug or propose a change

Search [existing issues](https://github.com/khanhtq29vn/contextcraft/issues) before
opening a new one. Small fixes can go straight to a pull request. For a new language,
a public API change, or a larger feature, start with an issue to discuss the scope.

- For a bug, include the ContextCraft version, how you installed it, and your OS and
  architecture. Share a minimal command or SDK snippet, relevant settings, and the
  expected and actual results. Use synthetic input and remove credentials and
  private source. [Bug report form](https://github.com/khanhtq29vn/contextcraft/issues/new?template=bug_report.yml)
- For a feature, describe the workflow or limitation and show the behavior you
  want with an example. [Feature request form](https://github.com/khanhtq29vn/contextcraft/issues/new?template=feature_request.yml)

Report suspected vulnerabilities privately. [Security policy](SECURITY.md)

## Development setup

Fork the repository and clone your fork with `git clone --recurse-submodules`.
For an existing checkout, run `git submodule update --init` before building.
Create a branch from `main` and run commands from the repository root.

Use a Git checkout for native development. GitHub's automatic source archives
omit the grammar submodules. The PyPI source distribution includes the grammar files.

For engine, CLI, or SDK work, install Zig 0.17.1, Python 3.14, Node 26, and pnpm
12.23.0, along with [uv](https://docs.astral.sh/uv/) and
[Just](https://just.systems/man/en/). The root `.python-version` selects Python 3.14
for local uv commands.

```sh
uv sync --locked
pnpm install --frozen-lockfile
uv run --locked prek install
just build
```

The uv workspace installs the SDK with the optional Python CLI. The prek command
installs commit and push hooks. `just build` builds the Zig library and native CLI
into `zig-out/`.

For website-only work, use Node 26, pnpm 12.23.0, and uv with Python 3.12. The site
generates reference pages without compiling the native engine. [Docs site guide](docs/README.md)

```sh
pnpm install --frozen-lockfile
pnpm dev
```

## Checks

Run the checks that cover your change before opening a pull request. Use
`just fmt` to format the workspace and `just fmt-check` to check it. Use
`pnpm fmt` for Markdown and website files.

| If you change                      | Run                                                           |
| ---------------------------------- | ------------------------------------------------------------- |
| Zig engine, native CLI, or queries | `just test-zig`                                               |
| C ABI or native handle behavior    | `just test-abi` and `just test-python`                        |
| Python SDK or CLI                  | `just python-check` and `just test-python`                    |
| Python packaging                   | `uv build --package contextcraft-ai`                          |
| Docs content or website            | `pnpm check`, `pnpm lint`, `pnpm fmt-check`, and `pnpm build` |

`just test` runs both the Zig and Python suites. To run the commit hooks across
tracked files, use `uv run --locked prek run --all-files`. The native and Python CI
matrix covers Linux, macOS, and Windows. [CI workflow](.github/workflows/ci.yml)

Native unit suites use sibling `_test.zig` files collected by
[`src/root_test.zig`](src/root_test.zig). Native integration suites and fixtures
are in [`tests/`](tests/), and Python SDK and CLI tests are in
[`python/tests/`](python/tests/). When adding a public language, add its case to
[`tests/fixtures/languages.json`](tests/fixtures/languages.json) with the relevant
manifests and expected local dependencies. The native, SDK, and CLI suites share
this corpus. Register new Zig test suites in the appropriate test entry point.

## Source layout

| Path                                            | Purpose                                                         |
| ----------------------------------------------- | --------------------------------------------------------------- |
| `src/root.zig`                                  | Public Zig library API                                          |
| `src/cli/`                                      | CLI and embedded playground                                     |
| `src/languages/`                                | Language-specific queries, extraction, projects, and resolution |
| `src/analysis/`, `src/project/`, `src/resolve/` | Shared analysis and dependency pipeline                         |
| `src/graph/`, `src/context/`, `src/secrets/`    | Ranking, output generation, and protection                      |
| `python/`                                       | Typed SDK and native package build hook                         |
| `pkg/quicktok/`                                 | Tokenizer package with embedded vocabularies                    |
| `pkg/grammars/`                                 | Pinned Tree-sitter parsers and their Zig build                  |

Keep language-specific behavior with its language. Edit authored guides in
`docs/content/` and Python API descriptions in the SDK docstrings. Use
`just docs-api` to refresh the generated API pages and language table.

## Pull requests

Target `main` and use the [pull request template](.github/PULL_REQUEST_TEMPLATE.md).
Link the issue if one exists. Describe the problem, the new behavior, and the
checks you ran. Include platform limits if they affect validation. For a performance
claim, compare both versions with the same input and build mode. Update the docs
when user-facing behavior changes.

Use Conventional Commits for commit messages and squash titles, for example
`fix(resolve): handle local module aliases`. Keep the diff focused and leave out
credentials, generated binaries, and temporary files.

Review any AI-assisted changes before submitting them. Verify the APIs and
commands against the implementation and submit code you can explain.

## Dependency updates and releases

The [Dependency updates workflow](.github/workflows/dependency-updates.yml) reports
new upstream Git revisions for the Zig dependencies and Tree-sitter grammars.
For a local report, run `python .github/dependency_updates.py --output <path>`.
Run the language and native integration checks before updating a grammar submodule
pin. Dependabot tracks Python, npm, and GitHub Actions updates.

[Release Please](.github/workflows/release-please.yml) manages version updates
and GitHub releases, which start CLI and Python publishing. Stable releases also
publish the documentation site. [Docs deployment guide](docs/README.md#build-and-deployment)
