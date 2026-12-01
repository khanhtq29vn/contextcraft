"""Private ABI declarations. Every owned native buffer is freed by its library."""

from __future__ import annotations

import ctypes as c
import json
import sys
from collections.abc import Callable
from functools import cache
from pathlib import Path
from typing import Any, overload

from .errors import ContextCraftError, SecretsDetectedError


class Bytes(c.Structure):
    _fields_ = [("data", c.POINTER(c.c_uint8)), ("len", c.c_size_t)]
    len: int

    @classmethod
    def encode(cls, value: bytes) -> Bytes:
        # ctypes propagates pointer ownership through nested structs and arrays.
        pointer = c.cast(c.c_char_p(value), c.POINTER(c.c_uint8))
        return cls(pointer, len(value))

    def copy(self) -> bytes:
        return c.string_at(self.data, self.len) if self.len else b""


class InputData(c.Structure):
    _fields_ = [
        ("path", Bytes),
        ("source", Bytes),
        ("language", Bytes),
        ("has_source", c.c_uint32),
    ]


class Error(c.Structure):
    _fields_ = [
        ("code", c.c_int),
        ("name", c.c_char_p),
        ("file", c.c_size_t),
        ("stage", c.c_char_p),
        ("line", c.c_size_t),
        ("column", c.c_size_t),
    ]
    code: int
    name: bytes | None
    file: int
    stage: bytes | None
    line: int
    column: int


@overload
def _bind(lib: c.CDLL, name: str, args: list[object], result: None) -> Callable[..., None]: ...


@overload
def _bind(
    lib: c.CDLL, name: str, args: list[object], result: type[c.c_int] | type[c.c_uint32]
) -> Callable[..., int]: ...


def _bind(
    lib: c.CDLL, name: str, args: list[object], result: type[c.c_int] | type[c.c_uint32] | None
) -> Callable[..., Any]:
    function = getattr(lib, name)
    function.argtypes = args
    function.restype = result
    return function


def check(status: int, error: Error) -> None:
    if status == 0:
        return
    name = (error.name or b"NativeError").decode("ascii", errors="replace")
    if error.stage:
        stage = error.stage.decode("ascii", errors="replace")
        name += f" ({stage}, file ID {error.file}"
        if error.line:
            name += f", line {error.line}, column {error.column}"
        name += ")"
    match status:
        case 1:
            raise ValueError(name)
        case 2:
            raise MemoryError(name)
        case 3:
            raise OSError(name)
        case 4:
            raise SecretsDetectedError(name)
        case _:
            raise ContextCraftError(name)


class Native:
    def __init__(self) -> None:
        filename = (
            "contextcraft.dll"
            if sys.platform == "win32"
            else "libcontextcraft.dylib"
            if sys.platform == "darwin"
            else "libcontextcraft.so"
        )
        path = Path(__file__).resolve().parent / "_lib" / filename
        if not path.is_file():
            raise ImportError(
                "Native ContextCraft library is missing. Run uv sync from the workspace."
            )
        self._lib = c.CDLL(str(path))
        abi = _bind(self._lib, "cc_abi_version", [], c.c_uint32)
        if abi() != 1:
            raise ImportError("Unsupported ContextCraft C ABI version")
        handle = c.c_void_p
        output = c.POINTER(handle)
        error = c.POINTER(Error)
        buffer = c.POINTER(Bytes)
        self.engine_new = _bind(self._lib, "cc_engine_new", [output, error], c.c_int)
        self.engine_free = _bind(self._lib, "cc_engine_free", [handle], None)
        self.analyze_path = _bind(
            self._lib, "cc_engine_analyze_path", [handle, Bytes, Bytes, output, error], c.c_int
        )
        self.analyze_files = _bind(
            self._lib,
            "cc_engine_analyze_files",
            [handle, Bytes, c.POINTER(Bytes), c.c_size_t, Bytes, output, error],
            c.c_int,
        )
        self.analyze_inputs = _bind(
            self._lib,
            "cc_engine_analyze_inputs",
            [handle, c.POINTER(InputData), c.c_size_t, Bytes, Bytes, output, error],
            c.c_int,
        )
        self.analysis_free = _bind(self._lib, "cc_analysis_free", [handle], None)
        self.analysis_metadata = _bind(
            self._lib, "cc_analysis_metadata", [handle, buffer, error], c.c_int
        )
        self.generate = _bind(
            self._lib, "cc_engine_generate", [handle, handle, Bytes, output, error], c.c_int
        )
        self.artifact_free = _bind(self._lib, "cc_artifact_free", [handle], None)
        self.artifact_content = _bind(
            self._lib, "cc_artifact_content", [handle, buffer, error], c.c_int
        )
        self.artifact_metadata = _bind(
            self._lib, "cc_artifact_metadata", [handle, buffer, error], c.c_int
        )
        self.buffer_free = _bind(self._lib, "cc_buffer_free", [buffer], None)
        self.tokenizer_new = _bind(self._lib, "cc_tokenizer_new", [Bytes, output, error], c.c_int)
        self.tokenizer_free = _bind(self._lib, "cc_tokenizer_free", [handle], None)
        self.count_batch = _bind(
            self._lib,
            "cc_tokenizer_count_batch",
            [handle, buffer, c.c_size_t, c.POINTER(c.c_size_t), error],
            c.c_int,
        )

    def metadata(self, function: Callable[..., int], handle: c.c_void_p) -> object:
        data = Bytes()
        error = Error()
        try:
            check(function(handle, c.byref(data), c.byref(error)), error)
            return json.loads(data.copy())
        finally:
            self.buffer_free(c.byref(data))


@cache
def native() -> Native:
    return Native()


def text_bytes(value: str | bytes) -> bytes:
    return value.encode("utf-8") if isinstance(value, str) else value
