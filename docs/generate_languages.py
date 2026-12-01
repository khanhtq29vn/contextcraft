"""Generate language support from registry detection rules and reviewed capabilities."""

from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
INTERNAL = {"markdown_inline"}


def generate() -> None:
    registry = (ROOT / "src/languages/registry.zig").read_text()
    descriptors = registry.split("pub const descriptors =", 1)[1].split("\n};", 1)[0]
    matches = list(re.finditer(r"\.id\s*=\s*\.(\w+)", descriptors))
    capabilities = json.loads((ROOT / "docs/languages.json").read_text())
    ids = {match[1] for match in matches} - INTERNAL

    if ids != set(capabilities):
        raise ValueError(
            f"Language capability coverage differs from registry: {ids ^ set(capabilities)}"
        )

    rows = []
    for index, match in enumerate(matches):
        if match[1] in INTERNAL:
            continue

        end = matches[index + 1].start() if index + 1 < len(matches) else len(descriptors)
        fields = descriptors[match.end() : end]
        files = []
        for field in ("extensions", "filenames"):
            values = re.search(rf"\.{field}\s*=\s*&\.\{{([^}}]*)\}}", fields)
            if field == "extensions" and values is None:
                raise ValueError(f"Missing detection rules for {match[1]}")
            if values:
                files.extend(re.findall(r'"([^"\\]*)"', values[1]))

        if not files:
            raise ValueError(f"No public detection rules for {match[1]}")
        item = capabilities[match[1]]
        cells = [item["name"], ", ".join(f"`{name}`" for name in files)]
        cells.extend(item[key] for key in ("outlines", "references", "projects"))
        rows.append((item["name"].casefold(), "| " + " | ".join(cells) + " |"))

    table = "\n".join(row for _, row in sorted(rows))
    template = (ROOT / "docs/languages.md").read_text()
    marker = "<!-- language-table -->"
    if template.count(marker) != 1:
        raise ValueError(f"Expected one {marker} placeholder")
    template = re.sub(r"\n\s*(?=<!-- language-table -->)", "\n", template)
    template = template.replace(marker, table)

    (ROOT / "docs/content/reference/languages.md").write_text(template)
    print(f"Generated support table for {len(rows)} languages")


if __name__ == "__main__":
    generate()
