"""Shared language corpus for SDK, CLI, and embedded syntax checks."""

import json
from pathlib import Path

import pytest
from contextcraft import Input

ROOT = Path(__file__).resolve().parents[2]
LANGUAGES = json.loads((ROOT / "tests/fixtures/languages.json").read_text(encoding="utf-8"))


@pytest.fixture(params=LANGUAGES, ids=lambda case: case["language"])
def language_case(request):
    return request.param


@pytest.fixture
def language_inputs(language_case):
    return [
        Input(file["path"], file["source"]) for file in [language_case, *language_case["files"]]
    ]


@pytest.fixture
def language_repository(language_inputs, tmp_path):
    for value in language_inputs:
        path = tmp_path / value.path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(value.source, encoding="utf-8")
    return tmp_path
