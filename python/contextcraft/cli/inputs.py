"""Validate targets and read explicit files without traversing a repository."""

from __future__ import annotations

import os
import stat
from dataclasses import dataclass, replace
from pathlib import Path

import click

from .. import Analysis, Config, Engine, Input


@dataclass(frozen=True)
class Targets:
    root: Path
    files: tuple[Path, ...] = ()

    @classmethod
    def parse(cls, targets: tuple[Path, ...], output: Path | None) -> Targets:
        targets = targets or (Path("."),)
        if len(targets) == 1 and targets[0].is_dir() and not targets[0].is_symlink():
            return cls(targets[0].resolve())
        root = Path.cwd().resolve()
        seen: set[Path] = set()
        for target in targets:
            if target.is_absolute() or "\\" in str(target) or ":" in str(target):
                raise click.UsageError("explicit files must be repository-relative paths")
            resolved = target.resolve(strict=True)
            if not resolved.is_relative_to(root) or target.is_symlink() or not target.is_file():
                raise click.UsageError(
                    f"expected a regular file inside the current directory: {target}"
                )
            if resolved in seen:
                raise click.UsageError(f"duplicate input: {target}")
            if output is not None and (
                resolved == output.resolve()
                or (output.exists() and os.path.samefile(target, output))
            ):
                raise click.UsageError("output cannot replace an explicit input file")
            seen.add(resolved)
        return cls(root, tuple(targets))

    def analyze(self, engine: Engine, config: Config, output: Path | None) -> Analysis:
        if not self.files:
            if output is not None and output.resolve().is_relative_to(self.root):
                relative = output.resolve().relative_to(self.root).as_posix()
                # Escape glob metacharacters so only this output is excluded.
                escaped = "".join("\\" + char if char in "\\*?[]#! " else char for char in relative)
                config = replace(config, exclude_patterns=(*config.exclude_patterns, "/" + escaped))
            return engine.analyze_path(self.root, config=config)
        inputs = [self.read(path, config.max_file_size_bytes) for path in self.files]
        return engine.analyze_inputs(inputs, root=self.root, config=config)

    def read(self, path: Path, limit: int) -> Input:
        descriptor = os.open(
            path, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0)
        )
        with os.fdopen(descriptor, "rb") as file:
            info = os.fstat(file.fileno())
            if not stat.S_ISREG(info.st_mode):
                raise click.UsageError(f"expected a regular file: {path}")
            source = file.read(limit + 1) if info.st_size <= limit else b""
        text = None
        if info.st_size <= limit and len(source) <= limit and b"\x00" not in source:
            try:
                text = source.decode("utf-8")
            except UnicodeDecodeError:
                pass
        return Input(path.resolve().relative_to(self.root).as_posix(), text)
