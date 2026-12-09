_default:
    @just --list

zig_sources := "build.zig build.zig.zon src tests pkg/grammars/build.zig pkg/grammars/build.zig.zon pkg/grammars/root.zig pkg/quicktok/build.zig pkg/quicktok/build.zig.zon pkg/quicktok/src"

fetch:
    zig build --fetch

build:
    zig build

fmt:
    zig fmt {{zig_sources}}
    pnpm fmt

fmt-check:
    zig fmt --check {{zig_sources}}
    pnpm fmt-check

test: test-zig test-python

test-zig:
    zig build test

test-abi:
    zig build abi-test -Doptimize=ReleaseSafe

test-python:
    uv run --locked pytest

python:
    uv sync --locked

python-check:
    uv run --locked ruff check .
    uv run --locked ruff format --check .
    uv run --locked pyrefly check

python-build:
    uv build --package contextcraft-ai

docs-api:
    pnpm --dir docs prepare-content

docs-dev:
    pnpm dev

docs-check:
    pnpm lint
    pnpm check

docs-build:
    pnpm build
