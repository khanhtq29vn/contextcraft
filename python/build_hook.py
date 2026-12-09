"""Build the native library and package the shared playground and pinned sources."""

from __future__ import annotations

import os
import platform
import shutil
import subprocess
import sys
import sysconfig
import tempfile
from pathlib import Path
from typing import Any

from hatchling.builders.hooks.plugin.interface import BuildHookInterface

LICENSE_PREFIXES = ("LICENSE", "LICENCE", "COPYING", "NOTICE", "COPYRIGHT", "UNLICENSE")


class NativeBuildHook(BuildHookInterface):
    _stage: Path | None = None

    def initialize(self, version: str, build_data: dict[str, Any]) -> None:
        package = Path(self.root)
        checkout = package.parent
        bundled = package / "_native_src"
        source = bundled if (bundled / "build.zig").is_file() else checkout
        if not (source / "build.zig").is_file():
            raise RuntimeError("The source distribution is missing its native Zig sources")
        include = build_data.setdefault("force_include", {})

        if self.target_name == "sdist":
            grammar_sources = source / "pkg/grammars/sources"
            grammars = [path for path in grammar_sources.glob("*") if path.is_dir()]
            if not grammars or any(not any(grammar.iterdir()) for grammar in grammars):
                raise RuntimeError("Initialize pkg/grammars with git submodule update --init")
            for name in ("build.zig", "build.zig.zon"):
                include[str(source / name)] = f"_native_src/{name}"
            ignored = {
                ".zig-cache",
                "zig-cache",
                "zig-out",
                "zig-pkg",
                "__pycache__",
                ".git",
                ".venv",
                ".ruff_cache",
                ".pyrefly_cache",
            }
            for name in ("src", "tests", "pkg", "include"):
                for directory, children, filenames in os.walk(source / name):
                    children[:] = sorted(child for child in children if child not in ignored)
                    for filename in sorted(filenames):
                        path = Path(directory) / filename
                        if (
                            path.is_relative_to(grammar_sources)
                            and path.suffix
                            not in {
                                ".c",
                                ".h",
                                ".inc",
                            }
                            and not filename.upper().startswith(LICENSE_PREFIXES)
                        ):
                            continue
                        if filename not in ignored and path.suffix not in {".pyc", ".pyo"}:
                            include[str(path)] = f"_native_src/{path.relative_to(source)}"
            include[str(source / "LICENSE")] = "_native_src/LICENSE"
            return

        if self.target_name != "wheel":
            return

        cache = source / ".zig-cache"
        cache.mkdir(exist_ok=True)
        self._stage = Path(tempfile.mkdtemp(prefix="python-", dir=cache))
        try:
            self._build(version, build_data, source, package, include)
        except BaseException:
            self._cleanup()
            raise

    def _build(
        self,
        version: str,
        build_data: dict[str, Any],
        source: Path,
        package: Path,
        include: dict[str, str],
    ) -> None:
        assert self._stage is not None
        command = [
            os.environ.get("ZIG", "zig"),
            "build",
            "python",
            "-Doptimize=ReleaseFast",
            "-Dcpu=baseline",
            "--prefix",
            str(self._stage),
        ]
        machine = platform.machine().lower()
        tag = sysconfig.get_platform().replace("-", "_").replace(".", "_")
        if sys.platform == "darwin":
            deployment = os.environ.get("MACOSX_DEPLOYMENT_TARGET", "13.0")
            arch = "aarch64" if machine == "arm64" else "x86_64"
            command.append(f"-Dtarget={arch}-macos.{deployment}")
            major, _, minor = deployment.partition(".")
            tag = f"macosx_{major}_{minor or '0'}_{machine}"
        subprocess.run(command, cwd=source, check=True)

        filename = (
            "contextcraft.dll"
            if sys.platform == "win32"
            else "libcontextcraft.dylib"
            if sys.platform == "darwin"
            else "libcontextcraft.so"
        )
        library = self._stage / ("bin" if sys.platform == "win32" else "lib") / filename
        html = source / "src/cli/playground/index.html"
        include[str(html)] = "contextcraft/cli/index.html"
        licenses = self._stage / "licenses"
        licenses.mkdir()
        shutil.copyfile(source / "LICENSE", licenses / "ContextCraft")
        shutil.copyfile(source / "build.zig.zon", licenses / "dependencies.zon")

        packages = Path(os.environ.get("ZIG_LOCAL_PKG_DIR", source / "zig-pkg"))
        if not packages.is_absolute():
            packages = source / packages
        # Native source packages can carry licenses in nested repository directories.
        for package_root, license_root in (
            (packages, licenses),
            (source / "pkg/grammars/sources", licenses / "grammars"),
        ):
            for dependency in sorted(package_root.iterdir()):
                if not dependency.is_dir():
                    continue
                for path in sorted(dependency.rglob("*")):
                    if path.is_file() and path.name.upper().startswith(LICENSE_PREFIXES):
                        destination = license_root / dependency.name / path.relative_to(dependency)
                        destination.parent.mkdir(parents=True, exist_ok=True)
                        shutil.copyfile(path, destination)
        include[str(library)] = f"contextcraft/_lib/{filename}"
        include[str(licenses)] = "contextcraft/_licenses"
        build_data["pure_python"] = False
        build_data["tag"] = f"py3-none-{tag}"

        if version == "editable":
            for native_file, directory in ((library, "_lib"), (html, "cli")):
                destination = package / "contextcraft" / directory
                destination.mkdir(exist_ok=True)
                temporary = destination / f".{native_file.name}.{os.getpid()}.tmp"
                try:
                    shutil.copy2(native_file, temporary)
                    temporary.replace(destination / native_file.name)
                finally:
                    temporary.unlink(missing_ok=True)

    def finalize(self, version: str, build_data: dict[str, Any], artifact_path: str) -> None:
        self._cleanup()

    def _cleanup(self) -> None:
        if self._stage is not None:
            shutil.rmtree(self._stage)
            self._stage = None
