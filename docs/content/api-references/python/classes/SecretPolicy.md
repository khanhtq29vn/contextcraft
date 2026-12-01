---
title: SecretPolicy
description: Python API reference for contextcraft.SecretPolicy.
---

<a id="contextcraft.SecretPolicy"></a>

# `contextcraft.SecretPolicy`

```python
SecretPolicy(mode: SecretMode = 'redact', allow_paths: tuple[str, ...] = ()) -> None
```

Output protection mode and path exemptions.

An allowed path bypasses both sensitive-file suppression and content scanning.

**Attributes:**

- [**allow_paths**](#contextcraft.SecretPolicy.allow_paths) (<code>tuple\[str, ...\]</code>) –
- [**mode**](#contextcraft.SecretPolicy.mode) (<code>[SecretMode](/api-references/python/types/SecretMode/#contextcraft.SecretMode)</code>) –

<a id="contextcraft.SecretPolicy.allow_paths"></a>

## `contextcraft.SecretPolicy.allow_paths`

```python
allow_paths: tuple[str, ...] = ()
```

<a id="contextcraft.SecretPolicy.mode"></a>

## `contextcraft.SecretPolicy.mode`

```python
mode: SecretMode = 'redact'
```
