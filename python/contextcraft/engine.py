"""Reusable engines and independently owned native analyses."""

from __future__ import annotations

import ctypes as c
import os
from collections.abc import Iterable
from typing import TypedDict, cast

from ._handle import Handle
from ._native import Bytes, Error, InputData, check, native, text_bytes
from .config import Config, Level
from .models import AnalysisMetadata, Artifact, Edge, File, Finding, Input, Resolution


class _FileData(TypedDict):
    id: int
    path: str
    language: str | None
    has_source: bool
    source_bytes: int
    has_syntax_errors: bool


class _EdgeData(TypedDict):
    importer: int
    dependency: int


class _ResolutionData(TypedDict):
    file: int
    reference_index: int
    outcome: dict[str, int | str]


class _MetadataData(TypedDict):
    files: list[_FileData]
    edges: list[_EdgeData]
    resolutions: list[_ResolutionData]
    project_count: int


class _FindingData(TypedDict):
    file: int
    location: str
    rule: str
    span: dict[str, int]


class _ArtifactData(TypedDict):
    tokens: int
    listing_count: int
    selection: list[Level]
    scores: list[float]
    findings: list[_FindingData]


class Analysis(Handle):
    """Native snapshot. metadata() exposes raw paths, never source contents."""

    def __init__(self, config: Config) -> None:
        super().__init__(native().analysis_free)
        self._config = config

    def metadata(self) -> AnalysisMetadata:
        """Return Python-owned file, graph, project, and resolution metadata.

        Paths belong to the raw analysis and do not receive artifact redaction.
        The returned values remain valid after this analysis closes.
        """
        with self._locked():
            lib = native()
            data = cast(
                "_MetadataData",
                lib.metadata(lib.analysis_metadata, self._require_open()),
            )
        return AnalysisMetadata(
            files=tuple(File(**file) for file in data["files"]),
            edges=tuple(Edge(**edge) for edge in data["edges"]),
            resolutions=tuple(
                Resolution(
                    file=value["file"],
                    reference_index=value["reference_index"],
                    target=cast("int | None", value["outcome"].get("resolved")),
                    reason=cast("str | None", value["outcome"].get("unresolved")),
                )
                for value in data["resolutions"]
            ),
            project_count=data["project_count"],
        )


class Engine(Handle):
    """Analyze repositories and generate protected, token-budgeted context.

    Reuse an engine to retain parsers, queries, and tokenizer resources. Calls on
    one engine are serialized, while separate engines may run concurrently.
    Use it as a context manager to release native resources when finished.
    """

    def __init__(self, config: Config | None = None) -> None:
        lib = native()
        self._config = config or Config()
        super().__init__(lib.engine_free)
        self._initialize(lib.engine_new)

    @property
    def config(self) -> Config:
        """Default immutable configuration used when creating new analyses."""
        return self._config

    def analyze_path(
        self, root: str | os.PathLike[str] = ".", *, config: Config | None = None
    ) -> Analysis:
        """Scan a directory and return a reusable, independently owned analysis.

        Args:
            root: Repository directory, defaulting to the current directory.
            config: Analysis settings, defaulting to the engine configuration.

        Returns:
            A native analysis to close explicitly or use as a context manager.
        """
        settings = config or self._config
        lib = native()
        analysis = Analysis(settings)
        with self._locked():
            analysis._initialize(
                lib.analyze_path,
                self._require_open(),
                Bytes.encode(os.fsencode(os.path.abspath(root))),
                Bytes.encode(settings._encode()),
            )
        return analysis

    def analyze_files(
        self,
        paths: Iterable[str | os.PathLike[str]],
        *,
        root: str | os.PathLike[str] = ".",
        config: Config | None = None,
    ) -> Analysis:
        """Read explicit repository-relative files through the native source loader.

        Discovery exclusions are bypassed. Paths cannot escape the root, sources
        obey the configured size limit, and unreadable or nonregular files fail.
        Binary, invalid UTF-8, and oversized sources remain path-only entries.
        """
        settings = config or self._config
        values = [Bytes.encode(os.fsencode(os.fspath(path).replace(os.sep, "/"))) for path in paths]
        array = (Bytes * len(values))(*values)
        lib = native()
        analysis = Analysis(settings)
        with self._locked():
            analysis._initialize(
                lib.analyze_files,
                self._require_open(),
                Bytes.encode(os.fsencode(os.path.abspath(root))),
                array,
                len(values),
                Bytes.encode(settings._encode()),
            )
        return analysis

    def analyze_inputs(
        self,
        inputs: Iterable[Input],
        *,
        root: str | os.PathLike[str] | None = None,
        config: Config | None = None,
    ) -> Analysis:
        """Analyze supplied sources without reading them from the filesystem.

        Args:
            inputs: Logical paths with text, bytes, or a path-only source of None.
            root: Optional directory used to resolve absolute build metadata paths.
            config: Analysis settings, defaulting to the engine configuration.

        Returns:
            An analysis whose retained data is independent of the engine.
        """
        settings = config or self._config
        values = [
            InputData(
                Bytes.encode(value.path.encode("utf-8")),
                Bytes.encode(text_bytes(value.source) if value.source is not None else b""),
                Bytes.encode(value.language.encode("ascii") if value.language else b""),
                int(value.source is not None),
            )
            for value in inputs
        ]
        array = (InputData * len(values))(*values)
        lib = native()
        analysis = Analysis(settings)
        with self._locked():
            analysis._initialize(
                lib.analyze_inputs,
                self._require_open(),
                array,
                len(values),
                Bytes.encode(os.fsencode(os.path.abspath(root)) if root is not None else b""),
                Bytes.encode(settings._encode()),
            )
        return analysis

    def generate(self, analysis: Analysis, config: Config | None = None) -> Artifact:
        """Generate context from an open analysis without rescanning its inputs.

        Args:
            analysis: Repository snapshot to rank and render.
            config: Generation settings, defaulting to the analysis configuration.

        Returns:
            Python-owned output, exact token count, scores, selection, and findings.

        Raises:
            SecretsDetectedError: Block mode rejects findings in the output view.
            ValueError: Settings are invalid or the output framing cannot fit.
        """
        settings = config or analysis._config
        lib = native()
        pointer = c.c_void_p()
        error = Error()
        try:
            # Engine then analysis is the fixed lock order for calls needing both.
            with self._locked(), analysis._locked():
                check(
                    lib.generate(
                        self._require_open(),
                        analysis._require_open(),
                        Bytes.encode(settings._encode()),
                        c.byref(pointer),
                        c.byref(error),
                    ),
                    error,
                )
            content = Bytes()
            check(lib.artifact_content(pointer, c.byref(content), c.byref(error)), error)
            text = content.copy().decode("utf-8")
            data = cast("_ArtifactData", lib.metadata(lib.artifact_metadata, pointer))
            return Artifact(
                content=text,
                tokens=data["tokens"],
                listing_count=data["listing_count"],
                selection=tuple(data["selection"]),
                scores=tuple(data["scores"]),
                findings=tuple(
                    Finding(
                        file=finding["file"],
                        location=finding["location"],
                        start=finding["span"]["start"],
                        end=finding["span"]["end"],
                        rule=finding["rule"],
                    )
                    for finding in data["findings"]
                ),
            )
        finally:
            lib.artifact_free(pointer)

    def run(self, root: str | os.PathLike[str] = ".", *, config: Config | None = None) -> Artifact:
        """Scan a directory, generate an artifact, and close the temporary analysis.

        Each call reads fresh inputs. Use analyze_path and generate separately
        when several outputs should share one repository snapshot.
        """
        with self._locked(), self.analyze_path(root, config=config) as analysis:
            return self.generate(analysis, config)
