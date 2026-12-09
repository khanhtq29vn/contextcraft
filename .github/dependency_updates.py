"""Report upstream revisions for Zig dependencies and grammar submodules."""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from configparser import ConfigParser
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import parse_qs, quote, urlsplit

ROOT = Path(__file__).resolve().parent.parent
MARKER = "<!-- contextcraft:upstream-dependency-updates -->"
TITLE = "Upstream dependency updates"
ENTRY = re.compile(r"\.(\w+)\s*=\s*\.\{([^{}]*)\}", re.DOTALL)
SHA = re.compile(r"[0-9a-f]{40}")
UPSTREAM_REPOSITORIES = {
    "https://github.com/kubkon/zig-yaml": "https://codeberg.org/kubkon/zig-yaml",
}
GRAMMAR_SOURCES = Path("pkg/grammars/sources")


@dataclass(frozen=True)
class Dependency:
    name: str
    manifest: str
    repository: str
    pinned: str
    branch: str | None = None

    @property
    def grammar(self) -> bool:
        return self.name.startswith("grammar_")

    @property
    def label(self) -> str:
        parent = Path(self.manifest).parent
        return self.name if parent == Path(".") else f"{parent.as_posix()}/{self.name}"


def field(source: str, name: str) -> str | None:
    match = re.search(rf'\.{name}\s*=\s*("(?:[^"\\]|\\.)*")', source)
    return json.loads(match[1]) if match else None


def git_pin(name: str, manifest: str, url: str, *, branch: str | None = None) -> Dependency:
    parsed = urlsplit(url.removeprefix("git+"))
    host = parsed.netloc
    if parsed.scheme != "https":
        raise ValueError(f"{manifest}:{name}: unsupported dependency URL {url!r}")
    if url.startswith("git+") and host in {"github.com", "codeberg.org"}:
        repository = parsed.path.strip("/").removesuffix(".git")
        pinned = parsed.fragment
        branch = branch or parse_qs(parsed.query).get("ref", [None])[0]
    elif host == "codeload.github.com":
        match = re.fullmatch(r"/([^/]+/[^/]+)/tar\.gz/([0-9a-f]{40})", parsed.path)
        if not match:
            raise ValueError(f"{manifest}:{name}: expected a commit-pinned GitHub archive")
        repository, pinned = match.groups()
        host = "github.com"
    elif host in {"github.com", "codeberg.org"}:
        match = re.fullmatch(r"/([^/]+/[^/]+)/archive/([0-9a-f]{40})\.tar\.gz", parsed.path)
        if not match:
            raise ValueError(f"{manifest}:{name}: expected a commit-pinned archive on {host}")
        repository, pinned = match.groups()
    else:
        raise ValueError(f"{manifest}:{name}: unsupported dependency URL {url!r}")

    if not re.fullmatch(r"[\w.-]+/[\w.-]+", repository) or not SHA.fullmatch(pinned):
        raise ValueError(f"{manifest}:{name}: invalid repository or Git revision")

    repository_url = f"https://{host}/{repository}"
    upstream_url = UPSTREAM_REPOSITORIES.get(repository_url, repository_url)
    return Dependency(name, manifest, upstream_url, pinned, branch)


def dependencies(root: Path = ROOT) -> list[Dependency]:
    root = root.resolve()
    manifests = [root / "build.zig.zon"]
    visited: set[Path] = set()
    result = []

    while manifests:
        manifest = manifests.pop(0).resolve()
        if not manifest.is_relative_to(root):
            raise ValueError(f"Local dependency escapes the repository: {manifest}")
        if manifest in visited:
            continue
        visited.add(manifest)
        relative = manifest.relative_to(root).as_posix()
        source = manifest.read_text(encoding="utf-8")
        found_urls = 0

        # These manifests use flat dependency records. Reject unrecognized URL
        # records rather than silently publishing a report with missing entries.
        for match in ENTRY.finditer(source):
            name, record = match.groups()
            if url := field(record, "url"):
                result.append(git_pin(name, relative, url))
                found_urls += 1
            elif local := field(record, "path"):
                manifests.append(manifest.parent / local / "build.zig.zon")

        if found_urls != len(re.findall(r"\.url\s*=", source)):
            raise ValueError(f"{relative}: unsupported dependency record layout")

    result.extend(grammar_dependencies(root))
    return sorted(result, key=lambda dependency: (dependency.grammar, dependency.label))


def command(*args: str) -> str:
    return subprocess.check_output(args, text=True, stderr=subprocess.PIPE, timeout=60)


def grammar_dependencies(root: Path) -> list[Dependency]:
    modules = ConfigParser(interpolation=None)
    with (root / ".gitmodules").open(encoding="utf-8") as stream:
        modules.read_file(stream)
    links = {}
    for entry in command(
        "git", "-C", str(root), "ls-files", "--stage", "-z", "--", GRAMMAR_SOURCES.as_posix()
    ).split("\0"):
        if not entry:
            continue
        details, path = entry.split("\t", 1)
        mode, commit, stage = details.split()
        if mode == "160000" and stage == "0":
            links[Path(path)] = commit

    result = []
    for module in modules.values():
        path = Path(module.get("path", ""))
        if path.parent != GRAMMAR_SOURCES:
            continue
        commit = links.pop(path, None)
        if commit is None:
            raise ValueError(f".gitmodules: missing gitlink for {path}")
        result.append(
            git_pin(
                f"grammar_{path.name}",
                ".gitmodules",
                f"git+{module['url']}#{commit}",
                branch=module.get("branch"),
            )
        )

    if not result or links:
        raise ValueError(".gitmodules and the grammar gitlinks do not match")
    return result


def upstream(dependency: Dependency) -> tuple[Dependency, str]:
    ref = f"refs/heads/{dependency.branch}" if dependency.branch else "HEAD"
    output = command(
        "git",
        "ls-remote",
        "--exit-code",
        "--",
        f"{dependency.repository}.git",
        ref,
    )
    rows = [line.split() for line in output.splitlines() if line.strip()]
    revisions = [row[0] for row in rows if len(row) == 2 and row[1] == ref]
    if len(revisions) != 1 or not SHA.fullmatch(revisions[0]):
        raise ValueError(f"{dependency.label}: expected one upstream revision for {ref}")
    return dependency, revisions[0]


def report(results: list[tuple[Dependency, str]], run_url: str | None = None) -> str:
    lines = [
        MARKER,
        "This report compares pinned commits for Zig dependencies and grammar submodules "
        "with their configured upstream branches. `HEAD` means the upstream’s default branch.",
        "Review compatibility before updating a pin.",
    ]
    if run_url:
        lines.append(f"[Latest workflow run]({run_url}).")

    for grammar, heading in ((False, "Normal dependencies"), (True, "Tree-sitter grammars")):
        checked = [
            (dependency, revision)
            for dependency, revision in results
            if dependency.grammar == grammar
        ]
        changed = [
            (dependency, revision)
            for dependency, revision in checked
            if dependency.pinned != revision
        ]
        lines.extend(["", f"## {heading}", ""])
        if not changed:
            lines.append(f"All {len(checked)} pins match their upstream Git revisions.")
            continue
        lines.extend(
            [
                f"{len(changed)} of {len(checked)} dependencies have different upstream revisions.",
                "",
                "| Dependency | Tracked branch | Pinned revision | Upstream revision | Changes |",
                "| --- | --- | --- | --- | --- |",
            ]
        )
        for dependency, revision in changed:
            repository = dependency.repository
            branch = (dependency.branch or "HEAD").replace("`", "\\`").replace("|", "\\|")
            label = dependency.label
            pinned = dependency.pinned
            lines.append(
                f"| `{label}` | `{branch}` "
                f"| [`{pinned[:12]}`]({repository}/commit/{pinned}) "
                f"| [`{revision[:12]}`]({repository}/commit/{revision}) "
                f"| [Compare]({repository}/compare/{pinned}...{revision}) |"
            )

    return "\n".join([*lines, ""])


def publish(output: Path, changed: bool) -> None:
    repo = os.environ["GH_REPO"]
    pages = json.loads(
        command("gh", "api", f"repos/{repo}/issues?state=all&per_page=100", "--paginate", "--slurp")
    )
    issue = next(
        (
            issue
            for page in pages
            for issue in page
            if "pull_request" not in issue
            and issue["user"]["login"] == "github-actions[bot]"
            and MARKER in (issue["body"] or "")
        ),
        None,
    )
    if issue is None and not changed:
        print("All dependency pins match upstream Git revisions. No issue to create.")
        return
    if issue is None:
        print(
            command(
                "gh",
                "issue",
                "create",
                "--repo",
                repo,
                "--title",
                TITLE,
                "--body-file",
                str(output),
            )
        )
    else:
        print(
            command(
                "gh",
                "issue",
                "edit",
                str(issue["number"]),
                "--repo",
                repo,
                "--body-file",
                str(output),
            )
        )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--publish", action="store_true", help="Create or update the report issue")
    args = parser.parse_args()
    pins = dependencies()
    with ThreadPoolExecutor(max_workers=8) as workers:
        results = list(workers.map(upstream, pins))

    run_url = None
    if run_id := os.environ.get("GITHUB_RUN_ID"):
        run_url = (
            f"{os.environ['GITHUB_SERVER_URL']}/{os.environ['GH_REPO']}/actions/runs/"
            f"{quote(run_id, safe='')}"
        )
    args.output.write_text(report(results, run_url), encoding="utf-8")
    changed = sum(dependency.pinned != revision for dependency, revision in results)
    print(f"Checked {len(pins)} Git pins. {changed} differ from upstream.")
    if args.publish:
        publish(args.output, bool(changed))


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        print(error.stderr or str(error), file=sys.stderr)
        sys.exit(1)
    except (ValueError, OSError, subprocess.TimeoutExpired) as error:
        print(error, file=sys.stderr)
        sys.exit(1)
