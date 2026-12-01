"""Bounded static metadata and asset resolution shared with the previous engine."""

from pathlib import Path

import pytest
from contextcraft import Config, Engine, Input

FIXTURES = Path(__file__).resolve().parents[2] / "tests/fixtures"


def fixture_inputs(name):
    root = FIXTURES / name
    return [
        Input(path.relative_to(root).as_posix(), path.read_bytes())
        for path in sorted(root.rglob("*"))
        if path.is_file()
    ]


def graph(inputs, workers=0):
    with (
        Engine(Config(analysis_workers=workers)) as engine,
        engine.analyze_inputs(inputs) as analysis,
    ):
        metadata = analysis.metadata()
        names = {file.id: file.path for file in metadata.files}
        return {(names[edge.importer], names[edge.dependency]) for edge in metadata.edges}


@pytest.mark.parametrize("workers", [1, 3])
def test_docker_context_ignores_flags_and_nested_builds(workers):
    inputs = fixture_inputs("docker")
    edges = graph(inputs, workers)
    assert {edge for edge in edges if edge[0] == "Dockerfile"} == {
        ("Dockerfile", "src/keep.py"),
        ("Dockerfile", "assets/a.txt"),
    }
    assert not any(edge[0] == "nested/Dockerfile" for edge in edges)


def test_docker_specific_ignore_overrides_root_and_copy_excludes():
    inputs = [
        Input("Dockerfile", "FROM scratch\nCOPY --exclude=drop.txt . /app/\n"),
        Input(".dockerignore", "keep.txt\n"),
        Input("Dockerfile.dockerignore", "ignore.txt\n"),
        Input("keep.txt", "keep"),
        Input("ignore.txt", "ignore"),
        Input("drop.txt", "drop"),
    ]
    edges = graph(inputs)
    assert ("Dockerfile", "keep.txt") in edges
    assert ("Dockerfile", "ignore.txt") not in edges
    assert ("Dockerfile", "drop.txt") not in edges
    inputs[2] = Input("Dockerfile.dockerignore")
    assert not graph(inputs)


def test_xcode_targets_synchronized_groups_and_cross_project_dependencies():
    inputs = fixture_inputs("xcode")
    edges = graph(inputs)
    assert ("App/Peer.swift", "Lib/Core.swift") in edges
    assert ("App/Main.swift", "App/Peer.swift") not in edges
    assert ("App/Main.swift", "Shared/Utility.swift") in edges
    assert ("App/Main.swift", "Lib/Core.swift") in edges
    assert not any(
        edge[0] == "App/Unused.swift" or edge[1].endswith(("Excluded.swift", "Unrelated.swift"))
        for edge in edges
    )


@pytest.mark.parametrize(
    "pattern", ["assets/[ab].txt", "assets/?.txt", "assets/**/entry.txt", "assets/*"]
)
def test_go_embed_patterns_and_descendants(pattern):
    edges = graph(
        [
            Input(
                "main.go",
                'package main\nimport _ "embed"\n//go:embed ' + pattern + "\nvar assets string\n",
            ),
            Input("assets/a.txt", "a"),
            Input("assets/c.txt", "c"),
            Input("assets/entry.txt", "root"),
            Input("assets/deep/entry.txt", "nested"),
            Input("assets/deep/other.txt", "nested"),
            Input("assets/_private.txt", "hidden"),
        ]
    )
    if pattern == "assets/[ab].txt":
        assert ("main.go", "assets/a.txt") in edges
        assert ("main.go", "assets/c.txt") not in edges
    elif pattern == "assets/?.txt":
        assert ("main.go", "assets/a.txt") in edges
        assert ("main.go", "assets/deep/other.txt") not in edges
    elif pattern == "assets/**/entry.txt":
        assert ("main.go", "assets/entry.txt") in edges
        assert ("main.go", "assets/deep/entry.txt") in edges
    else:
        assert ("main.go", "assets/deep/other.txt") in edges
    assert ("main.go", "assets/_private.txt") not in edges


@pytest.mark.parametrize("source", ["{ objects = { A = {}; A = {}; }; }", "{" * 70 + "}" * 70])
def test_invalid_xcode_metadata_is_rejected(source):
    with Engine() as engine, pytest.raises(ValueError):
        engine.analyze_inputs([Input("App.xcodeproj/project.pbxproj", source)])


@pytest.mark.parametrize(
    ("importer", "source", "dependency", "dependency_source"),
    [
        ("main.zig", 'const dep = @import("dep.zig");\n', "dep.zig", "pub const value = 1;\n"),
        ("main.rs", "mod dep;\nfn main() {}\n", "dep.rs", "pub fn value() {}\n"),
        (
            "main.cpp",
            '#include "dep.hpp"\nint main() { return 0; }\n',
            "dep.hpp",
            "class Dep {};\n",
        ),
        ("main.sh", "source ./dep.sh\n", "dep.sh", "echo hello\n"),
        ("main.lua", 'local dep = require("dep")\n', "dep.lua", "return {}\n"),
        ("main.rb", 'require_relative "dep"\n', "dep.rb", "class Dep; end\n"),
        ("main.R", 'source("dep.R")\n', "dep.R", "value <- 1\n"),
        (
            "main.graphql",
            '#import "./dep.graphql"\nquery { id }\n',
            "dep.graphql",
            "type Dep { id: ID }\n",
        ),
        (
            "main.proto",
            'syntax = "proto3"; import "dep.proto";\n',
            "dep.proto",
            'syntax = "proto3"; message Dep {}\n',
        ),
        ("schema.json", '{"$ref":"./dep.json#/items"}', "dep.json", '{"items":{}}'),
        ("kustomization.yaml", "resources:\n  - dep.yaml\n", "dep.yaml", "kind: ConfigMap\n"),
        ("main.tf", 'module "dep" { source = "./dep" }\n', "dep/main.tf", 'variable "value" {}\n'),
        ("Makefile", "include dep.mk\n", "dep.mk", "value = 1\n"),
        ("justfile", "import 'dep.just'\n", "dep.just", "hello:\n    echo hello\n"),
        ("CMakeLists.txt", "include(dep.cmake)\n", "dep.cmake", "set(value 1)\n"),
        (
            "Main.java",
            "import lib.Dep;\nclass Main {}\n",
            "lib/Dep.java",
            "package lib;\npublic class Dep {}\n",
        ),
        ("Main.kt", "import lib.Dep\nclass Main\n", "lib/Dep.kt", "package lib\nclass Dep\n"),
        ("main.ex", "alias Lib.Dep\n", "dep.ex", "defmodule Lib.Dep do\nend\n"),
        ("main.php", '<?php require_once "dep.php";\n', "dep.php", "<?php class Dep {}\n"),
        ("main.html", '<script src="dep.js"></script>\n', "dep.js", "export const value = 1;\n"),
        ("main.md", "[dependency](./dep.md)\n", "dep.md", "# Dependency\n"),
        ("main.rst", ".. include:: dep.rst\n", "dep.rst", "Dependency\n==========\n"),
        ("main.sql", "SELECT * FROM users;\n", "schema.sql", "CREATE TABLE users (id INTEGER);\n"),
        (
            "Main.vue",
            '<script>import Dep from "./dep.js";</script>\n',
            "dep.js",
            "export default {};\n",
        ),
        (
            "Main.svelte",
            '<script>import Dep from "./dep.js";</script>\n',
            "dep.js",
            "export default {};\n",
        ),
        ("main.tsx", 'import { Dep } from "./dep";\n', "dep.ts", "export const Dep = 1;\n"),
    ],
)
def test_other_language_dependency_families(importer, source, dependency, dependency_source):
    inputs = [Input(importer, source), Input(dependency, dependency_source)]
    if importer == "main.rs":
        inputs.append(
            Input(
                "Cargo.toml",
                '[package]\nname="demo"\nversion="0.1.0"\n[[bin]]\nname="demo"\npath="main.rs"\n',
            )
        )
    assert (importer, dependency) in graph(inputs)


def test_make_globs_preserve_character_classes_and_question_marks():
    edges = graph(
        [
            Input("Makefile", "include inc/[ab].mk inc/?.inc\n"),
            Input("inc/a.mk", "a = 1\n"),
            Input("inc/c.mk", "c = 1\n"),
            Input("inc/x.inc", "x = 1\n"),
            Input("inc/long.inc", "long = 1\n"),
        ]
    )
    assert ("Makefile", "inc/a.mk") in edges
    assert ("Makefile", "inc/x.inc") in edges
    assert ("Makefile", "inc/c.mk") not in edges
    assert ("Makefile", "inc/long.inc") not in edges


def test_docker_json_sources_and_bom_ignore_rules():
    edges = graph(
        [
            Input("Dockerfile", 'FROM scratch\nCOPY ["space dir/keep.txt", "drop.txt", "/app/"]\n'),
            Input(".dockerignore", "\ufeff# comment\ndrop.txt\n"),
            Input("space dir/keep.txt", "keep"),
            Input("drop.txt", "drop"),
        ]
    )
    assert ("Dockerfile", "space dir/keep.txt") in edges
    assert ("Dockerfile", "drop.txt") not in edges


def test_embedded_docker_examples_have_no_declared_build_context():
    assert not graph(
        [
            Input("README.md", "```dockerfile\nFROM scratch\nCOPY asset.txt /app/\n```\n"),
            Input("asset.txt", "asset"),
        ]
    )


def test_toml_values_do_not_create_guessed_imports():
    assert not graph([Input("config.toml", 'path = "dep.py"\n'), Input("dep.py", "pass\n")])


@pytest.mark.parametrize(
    "source",
    [
        'description: "!include dep.yaml"\n',
        "# entry: !include dep.yaml\ndescription: example\n",
        'description: "dep.yaml"\n',
    ],
)
def test_yaml_include_text_is_not_a_tag(source):
    assert not graph([Input("configuration.yaml", source), Input("dep.yaml", "value: 1\n")])


def test_yaml_include_tag_resolves_only_existing_local_files():
    edges = graph(
        [
            Input(
                "configuration.yaml", "entry: !include dep.yaml\nmissing: !include absent.yaml\n"
            ),
            Input("dep.yaml", "value: 1\n"),
            Input("unrelated.yaml", "value: 2\n"),
        ]
    )
    assert edges == {("configuration.yaml", "dep.yaml")}


@pytest.mark.parametrize(
    "source",
    [
        '{"description":"dep.json"}',
        '{"description":"$ref: dep.json"}',
        '{"$ref":"https://example.com/dep.json"}',
        '{"$ref":"#/definitions/dep.json"}',
    ],
)
def test_json_reference_text_and_nonlocal_references_do_not_create_edges(source):
    assert not graph([Input("schema.json", source), Input("dep.json", "{}")])


def test_missing_relative_python_import_does_not_guess_ancestor_packages():
    assert not graph(
        [
            Input("script/scaffold/templates/action.py", "from . import DOMAIN\n"),
            Input("script/__init__.py", ""),
            Input("script/scaffold/__init__.py", ""),
        ]
    )


@pytest.mark.parametrize("workers", [1, 3])
@pytest.mark.parametrize(
    ("language", "importer", "dependencies"),
    [
        ("dart", "lib/main.dart", {"lib/message.dart", "lib/part.dart"}),
        ("powershell", "main.ps1", {"helper.ps1", "Greeting.psd1"}),
        (
            "astro",
            "Greeting.astro",
            {"Card.astro", "message.ts", "client.ts", "theme.css", "logo.svg"},
        ),
        ("nix", "default.nix", {"helper.nix", "package/default.nix", "asset.txt"}),
    ],
)
def test_new_language_fixtures_through_python_abi(language, importer, dependencies, workers):
    with (
        Engine(Config(analysis_workers=workers)) as engine,
        engine.analyze_inputs(fixture_inputs(language)) as analysis,
    ):
        metadata = analysis.metadata()
        names = {file.id: file.path for file in metadata.files}
        main = next(file for file in metadata.files if file.path == importer)
        assert main.language == language
        assert not main.has_syntax_errors
        edges = {(names[edge.importer], names[edge.dependency]) for edge in metadata.edges}
        assert {(importer, dependency) for dependency in dependencies} <= edges
        for output_format in ("markdown", "json", "xml"):
            artifact = engine.generate(
                analysis, Config(budget_tokens=400, output_format=output_format)
            )
            assert artifact.tokens <= 400
            assert artifact.content


def test_new_languages_allow_explicit_overrides_and_markdown_fences():
    with Engine() as engine:
        for language, source in [
            ("dart", "String greet() => 'hello';\n"),
            ("powershell", "function Get-Greeting { return 'hello' }\n"),
            ("astro", "---\nconst name: string = 'world';\n---\n<h1>{name}</h1>\n"),
            ("nix", '{ greeting = name: "Hello ${name}"; }\n'),
        ]:
            with engine.analyze_inputs([Input("source.custom", source, language)]) as analysis:
                assert analysis.metadata().files[0].language == language
                assert not analysis.metadata().files[0].has_syntax_errors
            with engine.analyze_inputs(
                [Input("README.md", f"```{language}\n{source}```\n")]
            ) as analysis:
                assert not analysis.metadata().files[0].has_syntax_errors


def test_dart_and_astro_generated_directories_are_excluded(tmp_path):
    for name in ("main.dart", ".dart_tool/generated.dart", ".pub-cache/package.dart"):
        path = tmp_path / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("const value = 1;\n", encoding="utf-8")
    for name in ("Page.astro", ".astro/generated.astro"):
        path = tmp_path / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("<h1>Hello</h1>\n", encoding="utf-8")
    (tmp_path / "pubspec.yaml").write_text("name: demo\n", encoding="utf-8")
    generated = tmp_path / "build/generated.dart"
    generated.parent.mkdir()
    generated.write_text("const generated = 1;\n", encoding="utf-8")
    with Engine() as engine, engine.analyze_path(tmp_path) as analysis:
        assert {file.path for file in analysis.metadata().files} == {
            "main.dart",
            "Page.astro",
            "pubspec.yaml",
        }
