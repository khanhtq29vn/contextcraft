"""Failed native builds must not retain staging files in the checkout."""

import importlib.util
from pathlib import Path

import pytest


def test_failed_build_removes_staging_directory(tmp_path, monkeypatch):
    path = Path(__file__).resolve().parents[1] / "build_hook.py"
    spec = importlib.util.spec_from_file_location("contextcraft_build_hook", path)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    package = tmp_path / "python"
    package.mkdir()
    (tmp_path / "build.zig").touch()
    hook = module.NativeBuildHook(str(package), {}, None, None, str(tmp_path / "dist"), "wheel")

    def fail(*args, **kwargs):
        raise RuntimeError("native compilation failed")

    monkeypatch.setattr(module.subprocess, "run", fail)
    with pytest.raises(RuntimeError, match="native compilation failed"):
        hook.initialize("standard", {})
    assert hook._stage is None
    assert list((tmp_path / ".zig-cache").iterdir()) == []
