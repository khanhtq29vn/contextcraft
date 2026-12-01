"""Bounded mutation smoke test for the ctypes ABI, run in a disposable process."""

import ctypes as c
import json
import random
import sys

from contextcraft._native import Bytes, Error, InputData, native


def main(seed: int, iterations: int = 256) -> None:
    rng = random.Random(seed)
    lib = native()
    engine = c.c_void_p()
    failure = Error()
    assert lib.engine_new(c.byref(engine), c.byref(failure)) == 0
    try:
        for _ in range(iterations):
            payload = rng.randbytes(rng.randrange(96))
            path = b"fixture.txt"
            source = b"synthetic source\n"
            language = b""
            config = b"{}"
            has_source = 1
            mode = rng.randrange(6)
            if mode == 0:
                path = payload
            elif mode == 1:
                source = payload
            elif mode == 2:
                language = payload
            elif mode == 3:
                config = payload
            elif mode == 4:
                has_source = rng.randrange(4)
            else:
                config = json.dumps({"budget_tokens": rng.choice([0, 1, -1, True, 400])}).encode()
            item = InputData(
                Bytes.encode(path), Bytes.encode(source), Bytes.encode(language), has_source
            )
            analysis = c.c_void_p(1)
            status = lib.analyze_inputs(
                engine,
                c.byref(item),
                1,
                Bytes(),
                Bytes.encode(config),
                c.byref(analysis),
                c.byref(failure),
            )
            assert status == failure.code and 0 <= status <= 5
            if status:
                assert analysis.value is None
                continue
            try:
                metadata = Bytes()
                assert lib.analysis_metadata(analysis, c.byref(metadata), c.byref(failure)) == 0
                try:
                    assert isinstance(json.loads(metadata.copy())["files"], list)
                finally:
                    lib.buffer_free(c.byref(metadata))
                assert metadata.len == 0 and not metadata.data
                artifact = c.c_void_p(1)
                status = lib.generate(
                    engine,
                    analysis,
                    Bytes.encode(b'{"budget_tokens":400}'),
                    c.byref(artifact),
                    c.byref(failure),
                )
                if status:
                    assert status == 1 and artifact.value is None
                else:
                    lib.artifact_free(artifact)
            finally:
                lib.analysis_free(analysis)
    finally:
        lib.engine_free(engine)
    print(f"ctypes seed={seed}: {iterations} mutations passed")


if __name__ == "__main__":
    main(int(sys.argv[1]))
