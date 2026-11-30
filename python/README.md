# ContextCraft for Python

Generate ranked codebase context within an exact token budget using the Zig engine
through a typed Python SDK.

[![PyPI](https://img.shields.io/pypi/v/contextcraft-ai.svg)](https://pypi.org/project/contextcraft-ai/)
[![Python 3.12+](https://img.shields.io/badge/python-3.12%2B-blue.svg)](https://www.python.org/downloads/)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/khanhtq29vn/contextcraft/blob/main/LICENSE)

[Documentation](https://khanhtq29vn.github.io/contextcraft/docs/) ·
[PyPI](https://pypi.org/project/contextcraft-ai/)

## Installation

```sh
python -m pip install contextcraft-ai
```

## Usage

```python
from contextcraft import Config, Engine

config = Config(
    budget_tokens=8000,
    focus_query="authentication",
    output_format="markdown",
)
with Engine(config) as engine:
    artifact = engine.run(".")

print(artifact.content)
print(artifact.tokens)
```

Install the optional Click CLI and browser playground:

```sh
python -m pip install 'contextcraft-ai[cli]'
```

The CLI calls the SDK directly and serves the shared standalone playground page:

```sh
contextcraft . --budget 8000 -o context.md
contextcraft --playground .
```

See the [project README](https://github.com/khanhtq29vn/contextcraft#readme) for
configuration, supported languages, and secret protection.

## License

Licensed under the [MIT License](https://github.com/khanhtq29vn/contextcraft/blob/main/LICENSE).
