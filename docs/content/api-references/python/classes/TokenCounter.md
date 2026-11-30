---
title: TokenCounter
description: Python API reference for contextcraft.TokenCounter.
---

<a id="contextcraft.TokenCounter"></a>

# `contextcraft.TokenCounter`

```python
TokenCounter(encoding: Encoding = 'cl100k_base') -> None
```

Bases: <code>Handle</code>

Count UTF-8 text exactly with an embedded tokenizer vocabulary.

Use as a context manager or call close when finished. Special-token markers
are counted as ordinary text, and embedded NUL bytes are preserved.

**Functions:**

- [**close**](#contextcraft.TokenCounter.close) – Release native resources, with repeated calls safely ignored.
- [**count**](#contextcraft.TokenCounter.count) – Count one UTF-8 string or byte sequence with the selected vocabulary.
- [**count_batch**](#contextcraft.TokenCounter.count_batch) – Count several texts in one native call, preserving their input order.

**Attributes:**

- [**closed**](#contextcraft.TokenCounter.closed) (<code>bool</code>) – Whether native resources have been released.

<a id="contextcraft.TokenCounter.close"></a>

## `contextcraft.TokenCounter.close`

```python
close() -> None
```

Release native resources, with repeated calls safely ignored.

<a id="contextcraft.TokenCounter.closed"></a>

## `contextcraft.TokenCounter.closed`

```python
closed: bool
```

Whether native resources have been released.

<a id="contextcraft.TokenCounter.count"></a>

## `contextcraft.TokenCounter.count`

```python
count(text: str | bytes) -> int
```

Count one UTF-8 string or byte sequence with the selected vocabulary.

<a id="contextcraft.TokenCounter.count_batch"></a>

## `contextcraft.TokenCounter.count_batch`

```python
count_batch(texts: Iterable[str | bytes]) -> tuple[int, ...]
```

Count several texts in one native call, preserving their input order.
