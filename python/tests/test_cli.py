"""CLI filesystem behavior through the packaged entry point."""

import json
import subprocess
import sys
from pathlib import Path

import pytest
from contextcraft import Config, Engine


def run_cli(root: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, "-m", "contextcraft", *args],
        cwd=root,
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def test_ignore_rules_excludes_and_output_file(tmp_path):
    (tmp_path / ".gitignore").write_text("ignored.py\n", encoding="utf-8")
    for name in ("keep.py", "ignored.py", "excluded.py"):
        (tmp_path / name).write_text("def hello():\n    return 1\n", encoding="utf-8")
    output = tmp_path / "context.json"
    output.write_text("old artifact", encoding="utf-8")
    result = run_cli(
        tmp_path, ".", "--format", "json", "--exclude", "excluded.py", "-o", str(output)
    )
    assert result.returncode == 0, result.stderr
    files = json.loads(output.read_text(encoding="utf-8"))["files"]
    assert "keep.py" in files
    assert "ignored.py" not in files
    assert "excluded.py" not in files
    assert "context.json" not in files
    assert result.stdout == ""
    with Engine(Config(respect_gitignore=False)) as engine:
        with engine.analyze_path(tmp_path) as analysis:
            assert "ignored.py" in {file.path for file in analysis.metadata().files}


def test_failed_generation_preserves_output(tmp_path):
    output = tmp_path / "context.md"
    output.write_text("previous artifact", encoding="utf-8")
    (tmp_path / "secret.py").write_text('value = "' + "AKIA" + "A" * 16 + '"\n', encoding="utf-8")
    result = run_cli(tmp_path, ".", "--secrets", "block", "-o", str(output))
    assert result.returncode != 0
    assert output.read_text(encoding="utf-8") == "previous artifact"


def test_output_cannot_replace_explicit_input(tmp_path):
    source = tmp_path / "source.py"
    original = "def hello():\n    return 1\n"
    source.write_text(original, encoding="utf-8")
    result = run_cli(tmp_path, "source.py", "-o", "source.py")
    assert result.returncode != 0
    assert source.read_text(encoding="utf-8") == original


def test_config_overrides_and_explicit_files(tmp_path):
    (tmp_path / "a.py").write_text("def hello():\n    return 1\n", encoding="utf-8")
    (tmp_path / "b.py").write_text("def other():\n    return 2\n", encoding="utf-8")
    (tmp_path / ".contextcraft.json").write_text(
        json.dumps({"output_format": "json", "budget_tokens": 150, "focus_files": ["a.py"]}),
        encoding="utf-8",
    )
    result = run_cli(tmp_path, "a.py", "--budget", "300", "--focus-file", "b.py", "--stats")
    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout)["files"] == ["a.py"]
    assert "/300 tokens" in result.stderr
    assert "1 files" in result.stderr
    ignored = run_cli(tmp_path, "a.py", "--no-config")
    assert ignored.returncode == 0, ignored.stderr
    assert ignored.stdout.startswith("# Repository context")


def test_invalid_config_and_enum_fail_without_traceback(tmp_path):
    (tmp_path / ".contextcraft.json").write_text('{"unknown": 1}', encoding="utf-8")
    bad_config = run_cli(tmp_path)
    assert bad_config.returncode != 0
    assert "unknown configuration" in bad_config.stderr
    assert "Traceback" not in bad_config.stderr
    bad_enum = run_cli(tmp_path, "--secrets", "invalid")
    assert bad_enum.returncode == 2
    conflict = run_cli(tmp_path, "--config", ".contextcraft.json", "--no-config")
    assert conflict.returncode == 2


def test_size_units_and_empty_or_binary_inputs(tmp_path):
    (tmp_path / "empty.py").write_bytes(b"")
    (tmp_path / "binary.py").write_bytes(b"\x00binary")
    result = run_cli(
        tmp_path, "empty.py", "binary.py", "--format", "json", "--max-file-size", "1KiB"
    )
    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout)["files"] == ["empty.py", "binary.py"]
    assert run_cli(tmp_path, "--max-file-size", "4GiB").returncode == 2


@pytest.mark.parametrize("output", ["[a].json", "# report.json", "nested/[a].json"])
def test_output_glob_characters_do_not_exclude_other_files(tmp_path, output):
    (tmp_path / "a.py").write_text("pass\n", encoding="utf-8")
    (tmp_path / "a.json").write_text("{}", encoding="utf-8")
    (tmp_path / output).parent.mkdir(parents=True, exist_ok=True)
    result = run_cli(tmp_path, ".", "--format", "json", "-o", output)
    assert result.returncode == 0, result.stderr
    result = run_cli(tmp_path, ".", "--format", "json", "-o", output)
    assert result.returncode == 0, result.stderr
    files = json.loads((tmp_path / output).read_text(encoding="utf-8"))["files"]
    assert "a.py" in files
    assert "a.json" in files
    assert output not in files


def test_stdout_preserves_utf8_and_ansi_source_bytes(tmp_path):
    text = "日本語 \x1b[31mred\x1b[0m\n"
    (tmp_path / "notes.txt").write_text(text, encoding="utf-8")
    result = run_cli(tmp_path, "notes.txt")
    assert result.returncode == 0, result.stderr
    assert text in result.stdout


@pytest.mark.parametrize("output", ["[a].json", "nested/[a].json", "$CONTEXTCRAFT_OUTPUT.json"])
def test_windows_argument_expansion_preserves_literal_output(tmp_path, monkeypatch, output):
    import os
    from types import SimpleNamespace

    import click.core
    from contextcraft.cli import main

    monkeypatch.chdir(tmp_path)
    Path("nested").mkdir()
    originals = {"a.json": "{}", "nested/a.json": "{}", "a.py": "pass\n"}
    for path, content in originals.items():
        Path(path).write_text(content, encoding="utf-8")
    monkeypatch.setenv("CONTEXTCRAFT_OUTPUT", "expanded")
    # Exercise Click's Windows branch on every CI platform without changing
    # the process-wide os.name or pathlib's platform detection.
    monkeypatch.setattr(click.core, "os", SimpleNamespace(**(vars(os) | {"name": "nt"})))
    monkeypatch.setattr(sys, "argv", ["contextcraft", ".", "--format", "json", "-o", output])
    for _ in range(2):
        assert main() == 0
    assert Path(output).is_file()
    files = json.loads(Path(output).read_text(encoding="utf-8"))["files"]
    assert "a.json" in files and "a.py" in files
    assert output not in files
    for path, content in originals.items():
        assert Path(path).read_text(encoding="utf-8") == content
