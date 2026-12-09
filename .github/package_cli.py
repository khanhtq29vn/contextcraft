"""Validate release metadata and package a standalone CLI with its licenses."""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import tempfile
from pathlib import Path

try:
    import tomllib
except ModuleNotFoundError:
    import tomli as tomllib

ROOT = Path(__file__).resolve().parent.parent
TARGETS = (
    "x86_64-linux-musl",
    "aarch64-linux-musl",
    "x86_64-macos.13.0",
    "aarch64-macos.13.0",
    "x86_64-windows-gnu",
    "aarch64-windows-gnu",
)


def manifest_version(filename: str) -> str:
    zon = (ROOT / filename).read_text(encoding="utf-8")
    match = re.search(r'^\s*\.version\s*=\s*"([^"]+)"', zon, re.MULTILINE)
    if match is None:
        raise ValueError(f"{filename}: missing version")
    return match[1]


def release_version(tag: str | None) -> str:
    versions = {
        filename: manifest_version(filename)
        for filename in ("build.zig.zon", "pkg/quicktok/build.zig.zon")
    }
    version = tag.removeprefix("v") if tag is not None else versions["build.zig.zon"]
    if not re.fullmatch(r"\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?", version):
        raise ValueError(f"expected a release version, got {version!r}")
    for filename in ("pyproject.toml", "python/pyproject.toml"):
        with (ROOT / filename).open("rb") as stream:
            versions[filename] = tomllib.load(stream)["project"]["version"]
    for filename in ("package.json", "docs/package.json"):
        versions[filename] = json.loads((ROOT / filename).read_text(encoding="utf-8"))["version"]
    with (ROOT / "uv.lock").open("rb") as stream:
        packages = tomllib.load(stream)["package"]
    for name in ("contextcraft-ai", "contextcraft-workspace"):
        versions[f"uv.lock:{name}"] = next(
            (package["version"] for package in packages if package["name"] == name), None
        )
    for filename, actual in versions.items():
        if actual != version:
            raise ValueError(f"{filename}: version {actual!r} does not match release {version!r}")
    return version


def package(version: str, target: str, prefix: Path, output: Path) -> Path:
    windows = "-windows-" in target
    filename = "contextcraft.exe" if windows else "contextcraft"
    executable = prefix / "bin" / filename
    if not executable.is_file():
        raise FileNotFoundError(f"missing CLI executable: {executable}")
    dependencies = Path(os.environ.get("ZIG_LOCAL_PKG_DIR", ROOT / "zig-pkg"))
    if not dependencies.is_dir():
        raise FileNotFoundError("zig-pkg is missing. Build the CLI before packaging")

    output.mkdir(parents=True, exist_ok=True)
    name = f"contextcraft-{version}-{target}"
    with tempfile.TemporaryDirectory(prefix="contextcraft-release-") as temporary:
        bundle = Path(temporary) / name
        bundle.mkdir()
        shutil.copy2(executable, bundle / filename)
        (bundle / filename).chmod(0o755)
        for document in ("README.md", "LICENSE", "build.zig.zon"):
            shutil.copy2(ROOT / document, bundle / document)

        license_count = 0
        for source_root, license_root in (
            (dependencies, bundle / "licenses"),
            (ROOT / "pkg/grammars/sources", bundle / "licenses/grammars"),
        ):
            for dependency in sorted(source_root.iterdir()):
                if not dependency.is_dir():
                    continue
                for source in sorted(dependency.rglob("*")):
                    if source.is_file() and source.name.upper().startswith(
                        ("LICENSE", "LICENCE", "COPYING", "NOTICE", "COPYRIGHT", "UNLICENSE")
                    ):
                        destination = (
                            license_root / dependency.name / source.relative_to(dependency)
                        )
                        destination.parent.mkdir(parents=True, exist_ok=True)
                        shutil.copy2(source, destination)
                        license_count += 1
        if license_count == 0:
            raise ValueError("no dependency licenses found")

        archive = shutil.make_archive(
            str(output.resolve() / name),
            "zip" if windows else "gztar",
            root_dir=temporary,
            base_dir=name,
        )
    return Path(archive)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", help="release tag, required when packaging")
    parser.add_argument("--check", action="store_true", help="validate versions without packaging")
    parser.add_argument("--target", choices=TARGETS)
    parser.add_argument("--prefix", type=Path, default=Path("staging"))
    parser.add_argument("--output", type=Path, default=Path("dist"))
    args = parser.parse_args()
    if not args.check and args.tag is None:
        parser.error("--tag is required when packaging")
    try:
        version = release_version(args.tag)
        if not args.check:
            if args.target is None:
                parser.error("--target is required when packaging")
            print(package(version, args.target, args.prefix, args.output))
    except (OSError, ValueError) as error:
        parser.exit(1, f"{parser.prog}: {error}\n")


if __name__ == "__main__":
    main()
