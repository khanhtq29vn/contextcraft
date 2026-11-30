"""Bounded static metadata and asset resolution shared with the previous engine."""

from pathlib import Path

import pytest
from contextcraft import Config, Engine, Input

FIXTURES = Path(__file__).resolve().parents[2] / "tests/fixtures/xcode"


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
    inputs = [
        Input(
            "Dockerfile",
            "FROM scratch\nCOPY --exclude=src/drop.* src/ /app/\nCOPY assets/[ab].txt /assets/\nONBUILD COPY trigger.txt /trigger\nCOPY --from=stage stage.txt /stage\nADD https://example.com/remote /remote\nCOPY ../outside.txt /bad\n",
        ),
        Input(".dockerignore", "src/*\n!src/keep.py\nassets/b.txt\n"),
        Input("src/keep.py", "pass\n"),
        Input("src/drop.py", "pass\n"),
        Input("src/secret.py", "pass\n"),
        Input("assets/a.txt", "a"),
        Input("assets/b.txt", "b"),
        Input("assets/c.txt", "c"),
        Input("trigger.txt", "trigger"),
        Input("stage.txt", "stage"),
        Input("nested/Dockerfile", "FROM scratch\nCOPY src/ /app\n"),
    ]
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
    inputs = [
        Input(path.relative_to(FIXTURES).as_posix(), path.read_text())
        for path in sorted(FIXTURES.rglob("*"))
        if path.is_file()
    ]
    inputs += [
        Input("App/Main.swift", "import UtilModule\nimport LibKit\nstruct Main {}\n"),
        Input("App/Peer.swift", "import LibKit\nstruct Peer {}\n"),
        Input("App/Unused.swift", "import LibKit\nstruct Unused {}\n"),
        Input("Shared/Util.swift", "struct Util {}\n"),
        Input("Shared/Excluded.swift", "struct Excluded {}\n"),
        Input("Lib/Core.swift", "public struct Core {}\n"),
        Input("Lib/Unrelated.swift", "public struct Unrelated {}\n"),
    ]
    edges = graph(inputs)
    assert ("App/Peer.swift", "Lib/Core.swift") in edges
    assert ("App/Main.swift", "App/Peer.swift") not in edges
    assert ("App/Main.swift", "Shared/Util.swift") in edges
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
