"""Exercise the installed wheel without repository imports or test dependencies."""

import argparse
import importlib.util
import json
import subprocess
import sys
import tempfile
from importlib.resources import files
from pathlib import Path

from contextcraft import Config, Engine, Input, TokenCounter


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--without-cli", action="store_true")
    args = parser.parse_args()
    package = files("contextcraft")
    assert not package.joinpath("_bin").is_dir()
    assert b"<html" in package.joinpath("cli/index.html").read_bytes()
    config = Config(output_format="json", budget_tokens=300)
    with Engine(config) as engine:
        with engine.analyze_inputs(
            [Input("hello.py", "def hello():\n    return '日本語'\n")]
        ) as analysis:
            artifact = engine.generate(analysis)
            assert analysis.metadata().files[0].language == "python"
    assert json.loads(artifact.content)["files"] == ["hello.py"]
    assert "日本語" in artifact.content
    with TokenCounter() as counter:
        assert artifact.tokens == counter.count(artifact.content) <= config.budget_tokens

    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        (root / "nested").mkdir()
        (root / "nested/hello.py").write_text(
            "def hello():\n    return '日本語'\n", encoding="utf-8"
        )
        with Engine(config) as engine:
            with engine.analyze_files(["nested/hello.py"], root=root) as analysis:
                explicit = engine.generate(analysis)
            with engine.analyze_path(root) as analysis:
                scanned = engine.generate(analysis)
        assert explicit.content == scanned.content
        assert "日本語" in explicit.content

    result = subprocess.run(
        [sys.executable, "-I", "-m", "contextcraft", "--version"],
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=15,
        check=False,
    )
    if args.without_cli:
        assert importlib.util.find_spec("click") is None
        assert result.returncode == 2, result.stderr
        assert "contextcraft-ai[cli]" in result.stderr
        assert "Traceback" not in result.stderr
    else:
        assert result.returncode == 0, result.stderr
        assert result.stdout.startswith("contextcraft ")


if __name__ == "__main__":
    main()
