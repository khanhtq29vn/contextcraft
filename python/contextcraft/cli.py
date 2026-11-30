"""Launch the bundled Zig CLI with unchanged arguments and terminal streams."""

from __future__ import annotations

import os
import subprocess
import sys
from pathlib import Path


def main() -> int:
    filename = "contextcraft.exe" if os.name == "nt" else "contextcraft"
    executable = Path(__file__).resolve().parent / "_bin" / filename
    if not executable.is_file():
        raise SystemExit("The bundled CLI is missing. Run uv sync from the workspace.")

    argv = [str(executable), *sys.argv[1:]]
    if os.name != "nt":
        os.execv(str(executable), argv)

    try:
        return subprocess.run(argv, check=False).returncode
    except KeyboardInterrupt:
        return 130
