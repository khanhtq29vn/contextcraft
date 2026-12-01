"""Write UTF-8 artifacts without truncating existing output on failure."""

import os
import tempfile
from pathlib import Path


def write(path: Path, content: str) -> None:
    if path.is_symlink():
        raise ValueError("output cannot be a symlink")
    descriptor, name = tempfile.mkstemp(prefix=f".{path.name}.", suffix=".tmp", dir=path.parent)
    temporary = Path(name)
    try:
        with os.fdopen(descriptor, "wb") as file:
            file.write(content.encode("utf-8"))
            file.flush()
            os.fsync(file.fileno())
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)
