"""Exclusive handle access and cleanup, including finalization and fork guards."""

from __future__ import annotations

import ctypes as c
import os
import threading
import weakref
from collections.abc import Callable, Generator
from contextlib import contextmanager
from typing import TypeVar

from ._native import Error, check
from .errors import ClosedHandleError, ContextCraftError

_Handle = TypeVar("_Handle", bound="Handle")


def _release(release: Callable[..., None], pointer: c.c_void_p, pid: int) -> None:
    # An inherited engine can contain native locks owned by vanished threads.
    if os.getpid() == pid:
        release(pointer)


class Handle:
    def __init__(self, release: Callable[..., None]) -> None:
        pointer = c.c_void_p()
        try:
            self._pointer = pointer
            self._lock = threading.RLock()
            self._pid = os.getpid()
            self._finalizer = weakref.finalize(self, _release, release, pointer, self._pid)
        except BaseException:
            release(pointer)
            raise

    def _require_process(self) -> None:
        if os.getpid() != self._pid:
            raise ContextCraftError("Create a new native handle after fork")

    @contextmanager
    def _locked(self) -> Generator[None, None, None]:
        # Check before touching a lock potentially owned by a vanished thread.
        self._require_process()
        with self._lock:
            yield

    def _initialize(self, function: Callable[..., int], *args: object) -> None:
        # Register cleanup before C writes its output into this same pointer.
        error = Error()
        try:
            check(function(*args, c.byref(self._pointer), c.byref(error)), error)
        except BaseException:
            self.close()
            raise

    def _require_open(self) -> c.c_void_p:
        self._require_process()
        if not self._finalizer.alive:
            raise ClosedHandleError(f"{type(self).__name__} is closed")
        return self._pointer

    @property
    def closed(self) -> bool:
        """Whether native resources have been released."""
        with self._locked():
            return not self._finalizer.alive

    def close(self) -> None:
        """Release native resources, with repeated calls safely ignored."""
        with self._locked():
            self._finalizer()

    def __enter__(self: _Handle) -> _Handle:
        with self._locked():
            self._require_open()
        return self

    def __exit__(self, *_: object) -> None:
        self.close()
