"""Direct ctypes boundary contracts and isolated malformed-input mutations."""

import ctypes as c
import subprocess
import sys
from pathlib import Path

import pytest
from contextcraft._native import Bytes, Error, InputData, native


def test_null_arguments_clear_outputs_and_diagnostics():
    lib = native()
    error = Error()
    output = c.c_void_p(1)
    assert lib.engine_new(None, c.byref(error)) == 1
    assert error.code == 1 and error.stage is None
    assert lib.analyze_inputs(None, None, 0, Bytes(), Bytes(), c.byref(output), c.byref(error)) == 1
    assert output.value is None
    data = Bytes.encode(b"stale output")
    assert lib.analysis_metadata(None, c.byref(data), c.byref(error)) == 1
    assert not data.data and data.len == 0
    lib.buffer_free(c.byref(data))
    lib.engine_free(None)
    lib.analysis_free(None)
    lib.artifact_free(None)
    lib.tokenizer_free(None)


def test_null_pointer_nonzero_length_and_invalid_source_flags():
    lib = native()
    error = Error()
    engine = c.c_void_p()
    assert lib.engine_new(c.byref(engine), c.byref(error)) == 0
    try:
        output = c.c_void_p(1)
        malformed = Bytes(None, c.c_size_t(-1).value)
        assert (
            lib.analyze_inputs(engine, None, 0, Bytes(), malformed, c.byref(output), c.byref(error))
            == 1
        )
        assert output.value is None
        assert (
            lib.analyze_inputs(engine, None, 1, Bytes(), Bytes(), c.byref(output), c.byref(error))
            == 1
        )
        item = InputData(Bytes.encode(b"a.txt"), Bytes(), Bytes(), 2)
        assert (
            lib.analyze_inputs(
                engine, c.byref(item), 1, Bytes(), Bytes(), c.byref(output), c.byref(error)
            )
            == 1
        )
        assert output.value is None
        assert (
            lib.analyze_inputs(engine, None, 0, Bytes(), Bytes(), c.byref(output), c.byref(error))
            == 0
        )
        assert error.code == 0 and error.name is None and error.stage is None
        lib.analysis_free(output)
    finally:
        lib.engine_free(engine)


@pytest.mark.parametrize("seed", [1, 3735928559, 305419896])
def test_ctypes_mutations_in_subprocess(seed):
    script = Path(__file__).resolve().parents[2] / "tests/tools/fuzz_ctypes.py"
    result = subprocess.run(
        [sys.executable, "-I", str(script), str(seed)],
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stdout + result.stderr
    assert "256 mutations passed" in result.stdout
