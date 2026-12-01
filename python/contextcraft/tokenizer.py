"""Exact token counts using embedded vocabularies and one call per batch."""

from __future__ import annotations

import ctypes as c
from collections.abc import Iterable

from ._handle import Handle
from ._native import Bytes, Error, check, native, text_bytes
from .config import Encoding


class TokenCounter(Handle):
    """Count UTF-8 text exactly with an embedded tokenizer vocabulary.

    Use as a context manager or call close when finished. Special-token markers
    are counted as ordinary text, and embedded NUL bytes are preserved.
    """

    def __init__(self, encoding: Encoding = "cl100k_base") -> None:
        lib = native()
        super().__init__(lib.tokenizer_free)
        self._initialize(lib.tokenizer_new, Bytes.encode(encoding.encode("ascii")))

    def count(self, text: str | bytes) -> int:
        """Count one UTF-8 string or byte sequence with the selected vocabulary."""
        return self.count_batch((text,))[0]

    def count_batch(self, texts: Iterable[str | bytes]) -> tuple[int, ...]:
        """Count several texts in one native call, preserving their input order."""
        values = [Bytes.encode(text_bytes(text)) for text in texts]
        inputs = (Bytes * len(values))(*values)
        output = (c.c_size_t * len(values))()
        error = Error()
        with self._locked():
            check(
                native().count_batch(
                    self._require_open(), inputs, len(values), output, c.byref(error)
                ),
                error,
            )
        return tuple(output)
