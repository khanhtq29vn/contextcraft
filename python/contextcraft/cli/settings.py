"""Strict configuration loading and command line overrides."""

from __future__ import annotations

import json
import re
from dataclasses import asdict
from pathlib import Path
from typing import Any, cast

import click

from ..config import Config, SecretMode, SecretPolicy


def size(value: str) -> int:
    match = re.fullmatch(r"([0-9]+)(B|KB|MB|GB|KiB|MiB|GiB)?", value, re.IGNORECASE)
    if not match:
        raise click.BadParameter("expected bytes or an integer with KB, MB, GB, KiB, MiB, or GiB")
    units = {
        "b": 1,
        "kb": 1000,
        "mb": 1000**2,
        "gb": 1000**3,
        "kib": 1024,
        "mib": 1024**2,
        "gib": 1024**3,
    }
    result = int(match[1]) * units[(match[2] or "b").lower()]
    if not 0 < result < 2**32 - 1:
        raise click.BadParameter("size must be positive and below 4 GiB")
    return result


def unique_object(pairs: list[tuple[str, Any]]) -> dict[str, Any]:
    result: dict[str, Any] = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate configuration field: {key}")
        result[key] = value
    return result


def decode(source: str) -> dict[str, Any]:
    value = json.loads(source, object_pairs_hook=unique_object)
    if not isinstance(value, dict):
        raise ValueError("configuration must be a JSON object")
    return value


def load(root: Path, filename: Path | None, no_config: bool, overrides: dict[str, Any]) -> Config:
    if no_config and filename is not None:
        raise click.UsageError("--config and --no-config cannot be combined")
    data = dict[str, Any](asdict(Config()))
    if not no_config:
        path = filename or root / ".contextcraft.json"
        try:
            with path.open("rb") as file:
                source = file.read(1024 * 1024 + 1)
        except FileNotFoundError:
            if filename is not None:
                raise
        else:
            if len(source) > 1024 * 1024:
                raise ValueError("configuration exceeds 1 MiB")
            supplied = decode(source.decode("utf-8"))
            unknown = supplied.keys() - data.keys()
            if unknown:
                raise ValueError(f"unknown configuration fields: {', '.join(sorted(unknown))}")
            data.update(supplied)

    raw_policy = data.pop("secrets")
    if not isinstance(raw_policy, dict) or raw_policy.keys() - {"mode", "allow_paths"}:
        raise ValueError("invalid secrets configuration")
    policy: dict[str, Any] = {"mode": "redact", "allow_paths": (), **raw_policy}
    mode = overrides.pop("secret_mode")
    if mode is not None:
        policy["mode"] = mode
    policy["allow_paths"] = paths(policy["allow_paths"]) + overrides.pop("secret_allow")
    if policy["mode"] not in ("redact", "block", "off"):
        raise ValueError("secrets.mode must be redact, block, or off")

    defaults = asdict(Config())
    for key, value in overrides.items():
        if key in ("focus_files", "exclude_patterns", "include_directories"):
            data[key] = paths(data[key]) + value
        elif value is not None:
            data[key] = value
    for key, value in data.items():
        default = defaults[key]
        if isinstance(default, tuple):
            data[key] = paths(value)
        elif type(value) is not type(default):
            raise ValueError(f"invalid type for configuration field: {key}")
    for key, maximum in (("analysis_workers", 8), ("max_file_size_bytes", 2**32 - 2)):
        if not 0 <= data[key] <= maximum:
            raise ValueError(f"{key} must be between 0 and {maximum}")
    if data["budget_tokens"] <= 0:
        raise ValueError("budget_tokens must be positive")
    for pattern in data["exclude_patterns"]:
        if not pattern or pattern.startswith("!") or any(char in pattern for char in "\x00\r\n"):
            raise ValueError(
                "exclude patterns must be nonempty and cannot start with ! or contain newlines"
            )
    data["secrets"] = SecretPolicy(
        mode=cast(SecretMode, policy["mode"]), allow_paths=policy["allow_paths"]
    )
    return Config(**data)


def paths(value: Any) -> tuple[str, ...]:
    if not isinstance(value, (list, tuple)) or any(not isinstance(item, str) for item in value):
        raise ValueError("path collections must contain strings")
    return tuple(value)
