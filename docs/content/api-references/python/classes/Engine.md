---
title: Engine
description: Python API reference for contextcraft.Engine.
---

<a id="contextcraft.Engine"></a>

# `contextcraft.Engine`

```python
Engine(config: Config | None = None) -> None
```

Bases: <code>Handle</code>

Analyze repositories and generate protected, token-budgeted context.

Reuse an engine to retain parsers, queries, and tokenizer resources. Calls on
one engine are serialized, while separate engines may run concurrently.
Use it as a context manager to release native resources when finished.

**Functions:**

- [**analyze_files**](#contextcraft.Engine.analyze_files) – Read explicit repository-relative files through the native source loader.
- [**analyze_inputs**](#contextcraft.Engine.analyze_inputs) – Analyze supplied sources without reading them from the filesystem.
- [**analyze_path**](#contextcraft.Engine.analyze_path) – Scan a directory and return a reusable, independently owned analysis.
- [**close**](#contextcraft.Engine.close) – Release native resources, with repeated calls safely ignored.
- [**generate**](#contextcraft.Engine.generate) – Generate context from an open analysis without rescanning its inputs.
- [**run**](#contextcraft.Engine.run) – Scan a directory, generate an artifact, and close the temporary analysis.

**Attributes:**

- [**closed**](#contextcraft.Engine.closed) (<code>bool</code>) – Whether native resources have been released.
- [**config**](#contextcraft.Engine.config) (<code>[Config](/api-references/python/classes/Config/#contextcraft.Config)</code>) – Default immutable configuration used when creating new analyses.

<a id="contextcraft.Engine.analyze_files"></a>

## `contextcraft.Engine.analyze_files`

```python
analyze_files(paths: Iterable[str | os.PathLike[str]], *, root: str | os.PathLike[str] = '.', config: Config | None = None) -> Analysis
```

Read explicit repository-relative files through the native source loader.

Discovery exclusions are bypassed. Paths cannot escape the root, sources
obey the configured size limit, and unreadable or nonregular files fail.
Binary, invalid UTF-8, and oversized sources remain path-only entries.

<a id="contextcraft.Engine.analyze_inputs"></a>

## `contextcraft.Engine.analyze_inputs`

```python
analyze_inputs(inputs: Iterable[Input], *, root: str | os.PathLike[str] | None = None, config: Config | None = None) -> Analysis
```

Analyze supplied sources without reading them from the filesystem.

**Parameters:**

- **inputs** (<code>Iterable\[[Input](/api-references/python/classes/Input/#contextcraft.Input)\]</code>) – Logical paths with text, bytes, or a path-only source of None.
- **root** (<code>str | PathLike\[str\] | None</code>) – Optional directory used to resolve absolute build metadata paths.
- **config** (<code>[Config](/api-references/python/classes/Config/#contextcraft.Config) | None</code>) – Analysis settings, defaulting to the engine configuration.

**Returns:**

- <code>[Analysis](/api-references/python/classes/Analysis/#contextcraft.Analysis)</code> – An analysis whose retained data is independent of the engine.

<a id="contextcraft.Engine.analyze_path"></a>

## `contextcraft.Engine.analyze_path`

```python
analyze_path(root: str | os.PathLike[str] = '.', *, config: Config | None = None) -> Analysis
```

Scan a directory and return a reusable, independently owned analysis.

**Parameters:**

- **root** (<code>str | PathLike\[str\]</code>) – Repository directory, defaulting to the current directory.
- **config** (<code>[Config](/api-references/python/classes/Config/#contextcraft.Config) | None</code>) – Analysis settings, defaulting to the engine configuration.

**Returns:**

- <code>[Analysis](/api-references/python/classes/Analysis/#contextcraft.Analysis)</code> – A native analysis to close explicitly or use as a context manager.

<a id="contextcraft.Engine.close"></a>

## `contextcraft.Engine.close`

```python
close() -> None
```

Release native resources, with repeated calls safely ignored.

<a id="contextcraft.Engine.closed"></a>

## `contextcraft.Engine.closed`

```python
closed: bool
```

Whether native resources have been released.

<a id="contextcraft.Engine.config"></a>

## `contextcraft.Engine.config`

```python
config: Config
```

Default immutable configuration used when creating new analyses.

<a id="contextcraft.Engine.generate"></a>

## `contextcraft.Engine.generate`

```python
generate(analysis: Analysis, config: Config | None = None) -> Artifact
```

Generate context from an open analysis without rescanning its inputs.

**Parameters:**

- **analysis** (<code>[Analysis](/api-references/python/classes/Analysis/#contextcraft.Analysis)</code>) – Repository snapshot to rank and render.
- **config** (<code>[Config](/api-references/python/classes/Config/#contextcraft.Config) | None</code>) – Generation settings, defaulting to the analysis configuration.

**Returns:**

- <code>[Artifact](/api-references/python/classes/Artifact/#contextcraft.Artifact)</code> – Python-owned output, exact token count, scores, selection, and findings.

**Raises:**

- <code>[SecretsDetectedError](/api-references/python/classes/SecretsDetectedError/#contextcraft.SecretsDetectedError)</code> – Block mode rejects findings in the output view.
- <code>ValueError</code> – Settings are invalid or the output framing cannot fit.

<a id="contextcraft.Engine.run"></a>

## `contextcraft.Engine.run`

```python
run(root: str | os.PathLike[str] = '.', *, config: Config | None = None) -> Artifact
```

Scan a directory, generate an artifact, and close the temporary analysis.

Each call reads fresh inputs. Use analyze_path and generate separately
when several outputs should share one repository snapshot.
