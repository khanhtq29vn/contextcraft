# Contributing to ContextCraft

Keep changes focused on the behavior they improve, whether that is language
support, dependency resolution, context generation, the Python SDK, or documentation.
Participation follows the [Code of Conduct](CODE_OF_CONDUCT.md).

## Development setup

Install Zig 0.17.1, Python 3.14, [uv](https://docs.astral.sh/uv/),
[Just](https://just.systems/man/en/), and Node 26 with pnpm 12.23.0, then run these
commands from the repository root:

```sh
uv sync --locked
pnpm install --frozen-lockfile
uv run --locked prek install
just build
```

The workspace builds the native library and installs the optional Python CLI, while prek installs commit and
push hooks. Grammar packages include generated parsers, and Zig caches downloads
and compiled objects without a separate preparation step.
The root `.python-version` selects Python 3.14 for local uv commands.

## Checks

Before opening a pull request, run:

```sh
just fmt
just python-check
just test
uv run --locked prek run --all-files
```

`just fmt` formats Zig, web sources, Markdown, JSON, and YAML files, while `just fmt-check`
checks them without writing changes. `just python-check` checks Python formatting,
lint, and types. `pnpm lint` runs Oxlint with React and accessibility checks.
Commit hooks also check file metadata and potential private keys,
and push hooks run the native and Python tests. CI checks Linux, macOS, and Windows.

Native unit suites use sibling `_test.zig` files collected by `src/root_test.zig`.
Shared fixtures and native integration suites live in `tests/`, with Python and
CLI checks in `python/tests/`. The shared `tests/fixtures/languages.json` corpus
covers every public language across native, SDK, and CLI checks. Add a case there
when registering a language, including supporting manifests and expected local
dependencies. Add new suites to the appropriate test entry point.
`just test` runs both native and Python tests. Use `just test-zig` or
`just test-python` to run one group. CI also runs native tests in ReleaseSafe.

For changes to Python packaging, also build the distributions:

```sh
uv build --package contextcraft-ai
```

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

Follow [AGENTS.md](AGENTS.md) for naming, ownership, and test conventions. Keep
language-specific behavior with its language. The previous implementation is
available in Git history.

## Pull requests

Target `main` and explain the problem, resulting behavior, and checks you ran.
Include measurements for performance claims, using the same inputs and build mode
for both versions, and update documentation when user-facing behavior changes.

Use Conventional Commits for commit messages and squash titles, such as
`fix(resolve): handle local module aliases`. Keep unrelated cleanup, generated
binaries, and temporary artifacts out of the diff, and review the full CI results
before merging.

AI-assisted contributions follow the same review standard: read the changes,
verify APIs and commands against the implementation, and submit only code you
understand and can explain.

## Dependency update reports

The Dependency updates workflow checks upstream Git revisions weekly on Mondays
at 07:00 UTC and supports manual runs. It maintains one report issue with separate
sections for normal dependencies and Tree-sitter grammars. Both Zig manifests are
covered, including Quicktok's upstream source. Explicit branches in dependency URLs
are respected. Packaged sources supply their pinned revision through embedded Git
metadata. No package-registry version checks are performed. The workflow does not
change pins or close or reopen the report issue.
Python, npm, and GitHub Actions updates remain managed by Dependabot.

For a local preview, run `.github/dependency_updates.py` with Python and
`--output <path>` after `zig build --fetch`. Publishing requires the explicit `--publish` option, `GH_REPO`,
and an authenticated GitHub CLI. Grammar updates still need the native language
and integration checks before their pins are changed.

## Releases

Release Please manages version updates and GitHub releases through the
[release workflow](.github/workflows/release-please.yml), which starts CLI and
Python publishing. See the [docs guide](docs/README.md) for documentation builds
and deployment, and report vulnerabilities through [SECURITY.md](SECURITY.md).

## Documentation

Install Node 26 and pnpm 12.23.0, then use the root workspace commands:

```sh
pnpm install --frozen-lockfile
pnpm dev
pnpm check
pnpm build
```

The Docskit build writes the static site to `docs/dist/`. It refreshes Python API
Markdown with griffe2md in a separate docs-only
Python environment, copies the canonical assets from `logos/`, and builds the
search index. Edit authored content in `docs/content/` and Python docstrings for
the generated API pages. See [docs/README.md](docs/README.md) for the source layout.
