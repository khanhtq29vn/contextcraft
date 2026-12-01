"""Python-owned values that remain valid after native handles are closed."""

from __future__ import annotations

from dataclasses import dataclass

from .config import Level


@dataclass(frozen=True, slots=True)
class Input:
    path: str
    source: str | bytes | None = None
    language: str | None = None


@dataclass(frozen=True, slots=True)
class File:
    id: int
    path: str
    language: str | None
    has_source: bool
    has_syntax_errors: bool
    source_bytes: int = 0


@dataclass(frozen=True, slots=True)
class Edge:
    importer: int
    dependency: int


@dataclass(frozen=True, slots=True)
class Resolution:
    file: int
    reference_index: int
    target: int | None
    reason: str | None


@dataclass(frozen=True, slots=True)
class AnalysisMetadata:
    """Explicit raw-analysis metadata. Paths are not secret-redacted."""

    files: tuple[File, ...]
    edges: tuple[Edge, ...]
    resolutions: tuple[Resolution, ...]
    project_count: int


@dataclass(frozen=True, slots=True)
class Finding:
    """UTF-8 byte ranges in the original source or path. No matched values."""

    file: int
    location: str
    start: int
    end: int
    rule: str


@dataclass(frozen=True, slots=True)
class Artifact:
    content: str
    tokens: int
    listing_count: int
    selection: tuple[Level, ...]
    scores: tuple[float, ...]
    findings: tuple[Finding, ...]
