---
title: Analysis
description: Python API reference for contextcraft.Analysis.
---

<a id="contextcraft.Analysis"></a>

# `contextcraft.Analysis`

```python
Analysis(config: Config) -> None
```

Bases: <code>Handle</code>

Native snapshot. metadata() exposes raw paths, never source contents.

**Functions:**

- [**close**](#contextcraft.Analysis.close) – Release native resources, with repeated calls safely ignored.
- [**metadata**](#contextcraft.Analysis.metadata) – Return Python-owned file, graph, project, and resolution metadata.

**Attributes:**

- [**closed**](#contextcraft.Analysis.closed) (<code>bool</code>) – Whether native resources have been released.

<a id="contextcraft.Analysis.close"></a>

## `contextcraft.Analysis.close`

```python
close() -> None
```

Release native resources, with repeated calls safely ignored.

<a id="contextcraft.Analysis.closed"></a>

## `contextcraft.Analysis.closed`

```python
closed: bool
```

Whether native resources have been released.

<a id="contextcraft.Analysis.metadata"></a>

## `contextcraft.Analysis.metadata`

```python
metadata() -> AnalysisMetadata
```

Return Python-owned file, graph, project, and resolution metadata.

Paths belong to the raw analysis and do not receive artifact redaction.
The returned values remain valid after this analysis closes.
