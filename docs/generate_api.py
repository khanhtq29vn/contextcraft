"""Generate Markdown for the public Python API without loading native code."""

from __future__ import annotations

import json
import re
from pathlib import Path

from griffe import GriffeLoader, Parser
from griffe2md import render_object_docs

ROOT = Path(__file__).resolve().parent.parent
OUTPUT = ROOT / "docs/content/api-references/python"
HEADING = re.compile(r"^(#{1,6}) `(contextcraft\.[^`]+)`$", re.MULTILINE)
REFERENCE = re.compile(r"\[([^\]]+)\]\(#([^)]+)\)")


def main() -> None:
    loader = GriffeLoader(
        search_paths=[ROOT / "python"],
        allow_inspection=False,
        docstring_parser=Parser.google,
    )
    module = loader.load("contextcraft")
    loader.resolve_aliases(external=True)
    exports = sorted(module.exports or ())
    if not exports:
        raise ValueError("contextcraft.__all__ must declare its public API")

    pages: dict[Path, str] = {}
    canonical: dict[str, str] = {}
    anchors: dict[str, Path] = {}
    items: list[dict[str, str]] = []
    for name in exports:
        member = module.members[name]
        category = {"class": "classes", "function": "functions"}.get(member.kind.value, "types")
        destination = Path(category) / f"{name}.md"
        canonical[member.canonical_path] = member.path
        markdown = render_object_docs(
            member,
            {
                "heading_level": 1,
                "show_signature_annotations": True,
                "show_if_no_docstring": True,
                "merge_init_into_class": True,
                "inherited_members": True,
                "filters": ["!^_"],
            },
            format_md=True,
        )
        for match in HEADING.finditer(markdown):
            anchors[match[2]] = destination
        markdown = HEADING.sub(lambda match: f'<a id="{match[2]}"></a>\n\n{match[0]}', markdown)
        pages[destination] = markdown
        items.append(
            {
                "label": name,
                "href": f"/api-references/python/{destination.with_suffix('').as_posix()}/",
            }
        )

    def resolve_reference(match: re.Match[str], page: Path) -> str:
        label, target = match.groups()
        for source, public in canonical.items():
            if target == source or target.startswith(source + "."):
                target = public + target[len(source) :]
                break
        destination = anchors.get(target)
        if destination is None:
            return label
        relative = (
            ""
            if destination == page
            else f"/api-references/python/{destination.with_suffix('').as_posix()}/"
        )
        return f"[{label}]({relative}#{target})"

    OUTPUT.mkdir(parents=True, exist_ok=True)
    expected = set(pages) | {Path("index.md")}
    for existing in OUTPUT.rglob("*.md"):
        if existing.relative_to(OUTPUT) not in expected:
            existing.unlink()
    for filename, markdown in pages.items():
        title = filename.stem
        header = f"---\ntitle: {title}\ndescription: Python API reference for contextcraft.{title}.\n---\n\n"
        destination = OUTPUT / filename
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(
            header
            + REFERENCE.sub(
                lambda match, page=filename: resolve_reference(match, page), markdown
            ).rstrip()
            + "\n",
            encoding="utf-8",
        )
    index = [
        "---",
        "title: Python API",
        "description: Public classes and types in the ContextCraft Python SDK.",
        "---",
        "",
        "# Python API",
        "",
        "Generated from the public Python source with griffe2md. See the [Python guide](/docs/python/quickstart/) for complete examples.",
        "",
    ]
    for item in items:
        index.append(f"- [{item['label']}]({item['href']})")
    (OUTPUT / "index.md").write_text("\n".join(index) + "\n", encoding="utf-8")
    (OUTPUT.parent / "manifest.json").write_text(
        json.dumps(items, indent=2) + "\n", encoding="utf-8"
    )
    print(f"Generated {len(pages) + 1} Python API pages with griffe2md")


if __name__ == "__main__":
    main()
