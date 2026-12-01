---
title: Config
description: Python API reference for contextcraft.Config.
---

<a id="contextcraft.Config"></a>

# `contextcraft.Config`

```python
Config(secrets: SecretPolicy = SecretPolicy(), analysis_workers: int = 0, budget_tokens: int = 16000, focus_query: str = '', focus_files: tuple[str, ...] = (), output_format: OutputFormat = 'markdown', tokenizer_encoding: Encoding = 'cl100k_base', max_tier: Level = 'full', max_file_size_bytes: int = 16 * 1024 * 1024, respect_gitignore: bool = True, include_hidden: bool = True, use_default_excludes: bool = True, exclude_patterns: tuple[str, ...] = (), exclude_paths: tuple[str, ...] = (), include_directories: tuple[str, ...] = ()) -> None
```

Immutable analysis and generation settings shared with the native engine.

Use dataclasses.replace to change a request. Path collections are tuples,
and format, encoding, tier, and secret mode use lowercase string values.

**Attributes:**

- [**analysis_workers**](#contextcraft.Config.analysis_workers) (<code>int</code>) –
- [**budget_tokens**](#contextcraft.Config.budget_tokens) (<code>int</code>) –
- [**exclude_paths**](#contextcraft.Config.exclude_paths) (<code>tuple\[str, ...\]</code>) –
- [**exclude_patterns**](#contextcraft.Config.exclude_patterns) (<code>tuple\[str, ...\]</code>) –
- [**focus_files**](#contextcraft.Config.focus_files) (<code>tuple\[str, ...\]</code>) –
- [**focus_query**](#contextcraft.Config.focus_query) (<code>str</code>) –
- [**include_directories**](#contextcraft.Config.include_directories) (<code>tuple\[str, ...\]</code>) –
- [**include_hidden**](#contextcraft.Config.include_hidden) (<code>bool</code>) –
- [**max_file_size_bytes**](#contextcraft.Config.max_file_size_bytes) (<code>int</code>) –
- [**max_tier**](#contextcraft.Config.max_tier) (<code>[Level](/api-references/python/types/Level/#contextcraft.Level)</code>) –
- [**output_format**](#contextcraft.Config.output_format) (<code>[OutputFormat](/api-references/python/types/OutputFormat/#contextcraft.OutputFormat)</code>) –
- [**respect_gitignore**](#contextcraft.Config.respect_gitignore) (<code>bool</code>) –
- [**secrets**](#contextcraft.Config.secrets) (<code>[SecretPolicy](/api-references/python/classes/SecretPolicy/#contextcraft.SecretPolicy)</code>) –
- [**tokenizer_encoding**](#contextcraft.Config.tokenizer_encoding) (<code>[Encoding](/api-references/python/types/Encoding/#contextcraft.Encoding)</code>) –
- [**use_default_excludes**](#contextcraft.Config.use_default_excludes) (<code>bool</code>) –

<a id="contextcraft.Config.analysis_workers"></a>

## `contextcraft.Config.analysis_workers`

```python
analysis_workers: int = 0
```

<a id="contextcraft.Config.budget_tokens"></a>

## `contextcraft.Config.budget_tokens`

```python
budget_tokens: int = 16000
```

<a id="contextcraft.Config.exclude_paths"></a>

## `contextcraft.Config.exclude_paths`

```python
exclude_paths: tuple[str, ...] = ()
```

<a id="contextcraft.Config.exclude_patterns"></a>

## `contextcraft.Config.exclude_patterns`

```python
exclude_patterns: tuple[str, ...] = ()
```

<a id="contextcraft.Config.focus_files"></a>

## `contextcraft.Config.focus_files`

```python
focus_files: tuple[str, ...] = ()
```

<a id="contextcraft.Config.focus_query"></a>

## `contextcraft.Config.focus_query`

```python
focus_query: str = ''
```

<a id="contextcraft.Config.include_directories"></a>

## `contextcraft.Config.include_directories`

```python
include_directories: tuple[str, ...] = ()
```

<a id="contextcraft.Config.include_hidden"></a>

## `contextcraft.Config.include_hidden`

```python
include_hidden: bool = True
```

<a id="contextcraft.Config.max_file_size_bytes"></a>

## `contextcraft.Config.max_file_size_bytes`

```python
max_file_size_bytes: int = 16 * 1024 * 1024
```

<a id="contextcraft.Config.max_tier"></a>

## `contextcraft.Config.max_tier`

```python
max_tier: Level = 'full'
```

<a id="contextcraft.Config.output_format"></a>

## `contextcraft.Config.output_format`

```python
output_format: OutputFormat = 'markdown'
```

<a id="contextcraft.Config.respect_gitignore"></a>

## `contextcraft.Config.respect_gitignore`

```python
respect_gitignore: bool = True
```

<a id="contextcraft.Config.secrets"></a>

## `contextcraft.Config.secrets`

```python
secrets: SecretPolicy = field(default_factory=SecretPolicy)
```

<a id="contextcraft.Config.tokenizer_encoding"></a>

## `contextcraft.Config.tokenizer_encoding`

```python
tokenizer_encoding: Encoding = 'cl100k_base'
```

<a id="contextcraft.Config.use_default_excludes"></a>

## `contextcraft.Config.use_default_excludes`

```python
use_default_excludes: bool = True
```
