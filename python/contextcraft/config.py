"""Immutable settings shared with the Zig configuration decoder."""

from __future__ import annotations

import json
from dataclasses import asdict, dataclass, field
from typing import Literal

Encoding = Literal["cl100k_base", "o200k_base"]
OutputFormat = Literal["markdown", "json", "xml"]
Level = Literal["tree", "sigs", "skel", "full"]
SecretMode = Literal["redact", "block", "off"]


@dataclass(frozen=True, slots=True)
class SecretPolicy:
    """Output protection mode and path exemptions.

    An allowed path bypasses both sensitive-file suppression and content scanning.
    """

    mode: SecretMode = "redact"
    allow_paths: tuple[str, ...] = ()


@dataclass(frozen=True, slots=True)
class Config:
    """Immutable analysis and generation settings shared with the native engine.

    Use dataclasses.replace to change a request. Path collections are tuples,
    and format, encoding, tier, and secret mode use lowercase string values.
    """

    secrets: SecretPolicy = field(default_factory=SecretPolicy)
    analysis_workers: int = 0
    budget_tokens: int = 16_000
    focus_query: str = ""
    focus_files: tuple[str, ...] = ()
    output_format: OutputFormat = "markdown"
    tokenizer_encoding: Encoding = "cl100k_base"
    max_tier: Level = "full"
    max_file_size_bytes: int = 16 * 1024 * 1024
    respect_gitignore: bool = True
    include_hidden: bool = True
    use_default_excludes: bool = True
    exclude_patterns: tuple[str, ...] = ()
    exclude_paths: tuple[str, ...] = ()
    include_directories: tuple[str, ...] = ()

    def _encode(self) -> bytes:
        return json.dumps(asdict(self), ensure_ascii=False, allow_nan=False).encode("utf-8")
