"""Public SDK invariants, exercised against the built native library."""

import json
from dataclasses import replace
from pathlib import Path
from xml.etree import ElementTree

import pytest
from contextcraft import (
    ClosedHandleError,
    Config,
    Engine,
    Input,
    SecretPolicy,
    SecretsDetectedError,
    TokenCounter,
)

FIXTURES = Path(__file__).resolve().parents[2] / "tests" / "fixtures"


@pytest.mark.parametrize("encoding", ["cl100k_base", "o200k_base"])
@pytest.mark.parametrize("output_format", ["markdown", "json", "xml"])
def test_complete_output_fits_exact_budget(encoding, output_format):
    with Engine() as engine, engine.analyze_path(FIXTURES / "python") as analysis:
        with TokenCounter(encoding) as counter:
            for budget in (80, 200, 1000):
                config = Config(
                    budget_tokens=budget,
                    tokenizer_encoding=encoding,
                    output_format=output_format,
                )
                artifact = engine.generate(analysis, config)
                assert artifact.tokens == counter.count(artifact.content)
                assert artifact.tokens <= budget
                assert len(artifact.selection) == len(analysis.metadata().files)
                if output_format == "json":
                    assert isinstance(json.loads(artifact.content)["files"], list)
                elif output_format == "xml":
                    assert ElementTree.fromstring(artifact.content).tag == "context"


def test_analysis_and_artifact_survive_engine_and_scratch_reuse():
    engine = Engine()
    analysis = engine.analyze_inputs([Input("hello.py", "def hello():\n    return '日本語'\n")])
    first = engine.generate(analysis)
    for _ in range(3):
        assert engine.generate(analysis).content == first.content
    engine.close()
    metadata = analysis.metadata()
    analysis.close()
    analysis.close()
    assert metadata.files[0].path == "hello.py"
    assert "日本語" in first.content
    with pytest.raises(ClosedHandleError):
        analysis.metadata()
    with Engine() as replacement:
        with pytest.raises(ClosedHandleError):
            replacement.generate(analysis)


def test_secret_modes_do_not_mutate_raw_analysis():
    # Deliberately synthetic credential, never a live service key.
    secret = "AKIA" + "A" * 16
    config = Config(output_format="json", secrets=SecretPolicy(mode="redact"))
    with (
        Engine(config) as engine,
        engine.analyze_inputs([Input("settings.py", f'value = "{secret}"\n')]) as analysis,
    ):
        protected = engine.generate(analysis)
        assert secret not in protected.content
        assert "[REDACTED]" in protected.content
        assert protected.findings
        assert all(secret not in repr(finding) for finding in protected.findings)
        with pytest.raises(SecretsDetectedError):
            engine.generate(analysis, replace(config, secrets=SecretPolicy(mode="block")))
        raw = engine.generate(analysis, replace(config, secrets=SecretPolicy(mode="off")))
        assert secret in raw.content
        allowed = engine.generate(
            analysis, replace(config, secrets=SecretPolicy(allow_paths=("settings.py",)))
        )
        assert secret in allowed.content
        assert engine.generate(analysis).content == protected.content


def test_sensitive_file_is_excluded_from_source_output():
    with Engine() as engine, engine.analyze_inputs([Input(".env", "CUSTOM=value\n")]) as analysis:
        artifact = engine.generate(analysis)
        assert "CUSTOM=value" not in artifact.content
        assert any(finding.rule == "sensitive_file" for finding in artifact.findings)


def test_dependency_graph_and_worker_results():
    results = []
    for workers in (1, 2):
        with Engine(Config(analysis_workers=workers)) as engine:
            with engine.analyze_path(FIXTURES / "python") as analysis:
                metadata = analysis.metadata()
                paths = {file.id: file.path for file in metadata.files}
                edges = {(paths[edge.importer], paths[edge.dependency]) for edge in metadata.edges}
                assert ("app/auth.py", "app/session.py") in edges
                results.append((paths, edges, engine.generate(analysis).content))
    assert results[0] == results[1]


@pytest.mark.parametrize("path", ["../outside.py", "/absolute.py", "C:\\file.py"])
def test_invalid_logical_paths(path):
    with Engine() as engine, pytest.raises(ValueError):
        engine.analyze_inputs([Input(path, "pass\n")])


def test_duplicate_inputs_and_zero_budget_are_errors():
    with Engine() as engine:
        with pytest.raises(ValueError):
            engine.analyze_inputs([Input("a.py", "pass"), Input("a.py", "pass")])
        with engine.analyze_inputs([]) as analysis:
            with pytest.raises(ValueError, match="InvalidTokenBudget"):
                engine.generate(analysis, Config(budget_tokens=0))
            with pytest.raises(ValueError, match="BudgetTooSmall"):
                engine.generate(analysis, Config(budget_tokens=1))


def test_tokenizer_batch_and_closed_handle():
    counter = TokenCounter()
    texts = ("", "hello", "日本語\x00text", "<|endoftext|>")
    assert counter.count_batch(iter(texts)) == tuple(counter.count(text) for text in texts)
    assert counter.count_batch([]) == ()
    counter.close()
    counter.close()
    with pytest.raises(ClosedHandleError):
        counter.count("hello")


@pytest.mark.parametrize("mode", ["directory", "in_memory"])
@pytest.mark.parametrize(
    ("fixture", "importer", "dependency"),
    [
        ("javascript", "main.js", "helper.js"),
        ("typescript", "main.ts", "helper.ts"),
        ("rust", "src/lib.rs", "src/helper.rs"),
        ("c", "main.c", "helper.h"),
        ("cpp", "main.cpp", "greeting.hpp"),
        ("css", "main.css", "theme.css"),
        ("scss", "main.scss", "_theme.scss"),
        ("scala", "app/Main.scala", "lib/Helper.scala"),
        ("csharp", "app/Main.cs", "lib/Helper.cs"),
        ("go", "greeting.go", "internal/message/greeting.go"),
        ("java", "Greeting.java", "message/Helper.java"),
        ("kotlin", "Greeting.kt", "message/Helper.kt"),
        ("ruby", "greeting.rb", "message.rb"),
        ("php", "greeting.php", "message.php"),
        ("swift", "Greeting.swift", "Sources/Message/Message.swift"),
        ("zig", "greeting.zig", "message.zig"),
    ],
)
def test_language_fixtures_resolve_imports(fixture, importer, dependency, mode):
    root = FIXTURES / fixture
    with Engine() as engine:
        if mode == "directory":
            analysis = engine.analyze_path(root)
        else:
            inputs = [
                Input(path.relative_to(root).as_posix(), path.read_bytes())
                for path in sorted(root.rglob("*"))
                if path.is_file()
            ]
            analysis = engine.analyze_inputs(inputs)
        with analysis:
            metadata = analysis.metadata()
            paths = {file.id: file.path for file in metadata.files}
            edges = {(paths[edge.importer], paths[edge.dependency]) for edge in metadata.edges}
            assert (importer, dependency) in edges
            assert not any(file.has_syntax_errors for file in metadata.files)


def test_xcode_fixture_resolves_target_modules():
    with Engine() as engine, engine.analyze_path(FIXTURES / "xcode") as analysis:
        metadata = analysis.metadata()
        paths = {file.id: file.path for file in metadata.files}
        edges = {(paths[edge.importer], paths[edge.dependency]) for edge in metadata.edges}
        assert metadata.project_count == 2
        assert ("App/Main.swift", "Lib/Core.swift") in edges
        assert ("App/Main.swift", "Shared/Utility.swift") in edges
        assert ("App/Main.swift", "Shared/Excluded.swift") not in edges
