"""The standalone and Python CLIs share artifact and filesystem semantics."""

import json
import os
import subprocess
import sys
from pathlib import Path

import pytest
from contextcraft import TokenCounter

ROOT = Path(__file__).resolve().parents[2]


@pytest.fixture(scope="module")
def native_cli():
    filename = "contextcraft.exe" if os.name == "nt" else "contextcraft"
    binary = ROOT / "zig-out/bin" / filename
    if not binary.is_file():
        pytest.skip("build the native CLI with zig build cli -Doptimize=ReleaseFast")
    return binary


def run(binary, root, *args):
    command = [sys.executable, "-m", "contextcraft"] if binary is None else [str(binary)]
    return subprocess.run(
        [*command, *args],
        cwd=root,
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=15,
        check=False,
    )


@pytest.fixture
def repository(tmp_path):
    (tmp_path / "app").mkdir()
    (tmp_path / "app/auth.py").write_text(
        "from app.session import Session\n\ndef authenticate(user):\n    return Session(user)\n",
        encoding="utf-8",
    )
    (tmp_path / "app/session.py").write_text(
        'class Session:\n    """An authenticated user session."""\n    pass\n', encoding="utf-8"
    )
    (tmp_path / "ignored.py").write_text("ignored = True\n", encoding="utf-8")
    (tmp_path / ".gitignore").write_text("ignored.py\n", encoding="utf-8")
    (tmp_path / "omit.py").write_text("omit = True\n", encoding="utf-8")
    return tmp_path


@pytest.mark.parametrize("output_format", ["markdown", "json", "xml"])
@pytest.mark.parametrize(
    "options",
    [
        (),
        ("--focus", "authentication", "--focus-file", "app/**", "--exclude", "omit.py"),
        ("--no-gitignore", "--no-default-excludes"),
    ],
)
def test_artifacts_and_token_counts_match(native_cli, repository, output_format, options):
    args = (".", "--format", output_format, "--budget", "300", *options)
    native = run(native_cli, repository, *args)
    python = run(None, repository, *args)
    assert native.returncode == 0, native.stderr
    assert python.returncode == 0, python.stderr
    assert native.stdout == python.stdout
    with TokenCounter() as counter:
        assert counter.count(native.stdout) <= 300
    if output_format == "json":
        files = json.loads(native.stdout)["files"]
        assert "app/auth.py" in files and "app/session.py" in files
        if "--no-gitignore" not in options:
            assert "ignored.py" not in files
        if "--exclude" in options:
            assert "omit.py" not in files


@pytest.mark.parametrize("secret_mode", ["redact", "off", "block"])
def test_secret_policy_and_failed_output_preservation_match(native_cli, tmp_path, secret_mode):
    # Synthetic fixture value, never a live credential.
    secret = "AKIA" + "A" * 16
    (tmp_path / "settings.py").write_text(f'value = "{secret}"\n', encoding="utf-8")
    output = tmp_path / "context.json"
    artifacts = []
    for binary in (native_cli, None):
        output.write_text("previous artifact", encoding="utf-8")
        result = run(
            binary, tmp_path, ".", "--format", "json", "--secrets", secret_mode, "-o", output.name
        )
        if secret_mode == "block":
            assert result.returncode != 0
            assert output.read_text(encoding="utf-8") == "previous artifact"
        else:
            assert result.returncode == 0, result.stderr
            artifacts.append(output.read_text(encoding="utf-8"))
    if artifacts:
        assert artifacts[0] == artifacts[1]
        assert (secret in artifacts[0]) == (secret_mode == "off")
        assert output.name not in json.loads(artifacts[0])["files"]


def test_explicit_files_bypass_ignores_and_refuse_output_aliases(native_cli, repository):
    artifacts = []
    for binary in (native_cli, None):
        result = run(binary, repository, "ignored.py", "app/auth.py", "--format", "json")
        assert result.returncode == 0, result.stderr
        assert json.loads(result.stdout)["files"] == ["ignored.py", "app/auth.py"]
        artifacts.append(result.stdout)
        path = repository / "ignored.py"
        original = path.read_bytes()
        result = run(binary, repository, "ignored.py", "-o", "ignored.py")
        assert result.returncode != 0
        assert path.read_bytes() == original
    assert artifacts[0] == artifacts[1]


def test_literal_output_path_does_not_replace_matching_input(native_cli, repository):
    (repository / "a.json").write_text("{}", encoding="utf-8")
    artifacts = []
    for binary in (native_cli, None):
        for _ in range(2):
            result = run(binary, repository, ".", "--format", "json", "-o", "[a].json")
            assert result.returncode == 0, result.stderr
        assert (repository / "a.json").read_text(encoding="utf-8") == "{}"
        artifact = (repository / "[a].json").read_text(encoding="utf-8")
        files = json.loads(artifact)["files"]
        assert "a.json" in files and "[a].json" not in files
        artifacts.append(artifact)
    assert artifacts[0] == artifacts[1]


@pytest.mark.parametrize("language", ["dart", "powershell", "astro", "nix"])
@pytest.mark.parametrize("output_format", ["markdown", "json", "xml"])
def test_language_fixture_artifacts_match(native_cli, language, output_format):
    root = ROOT / "tests/fixtures" / language
    args = (".", "--format", output_format, "--budget", "400")
    native = run(native_cli, root, *args)
    python = run(None, root, *args)
    assert native.returncode == 0, native.stderr
    assert python.returncode == 0, python.stderr
    assert native.stdout == python.stdout
    with TokenCounter() as counter:
        assert counter.count(native.stdout) <= 400
