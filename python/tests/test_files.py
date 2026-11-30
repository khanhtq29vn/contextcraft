"""Explicit filesystem inputs use bounded native loading and retain ownership."""

import os
from pathlib import Path

import pytest
from contextcraft import Config, Engine


def symlink(link: Path, target: Path, *, directory: bool = False) -> None:
    try:
        link.symlink_to(target, target_is_directory=directory)
    except (OSError, NotImplementedError) as error:
        pytest.skip(f"symlinks unavailable: {error}")


def test_explicit_files_preserve_order_and_bypass_discovery_exclusions(tmp_path):
    (tmp_path / "nested").mkdir()
    (tmp_path / "nested/日本語.txt").write_text("こんにちは\n", encoding="utf-8")
    (tmp_path / "other.txt").write_text("other\n", encoding="utf-8")
    (tmp_path / ".gitignore").write_text("*.txt\n", encoding="utf-8")
    config = Config(exclude_patterns=("*.txt",), exclude_paths=("other.txt",))
    with Engine(config) as engine:
        analysis = engine.analyze_files(["other.txt", Path("nested/日本語.txt")], root=tmp_path)
    try:
        metadata = analysis.metadata()
        assert [file.path for file in metadata.files] == ["other.txt", "nested/日本語.txt"]
        assert all(file.has_source for file in metadata.files)
    finally:
        analysis.close()


@pytest.mark.parametrize("workers", [1, 3])
def test_source_omissions_and_empty_sources(tmp_path, workers):
    sources = {
        "empty.txt": b"",
        "binary.txt": b"hello\x00world",
        "invalid.txt": b"\xff",
        "large.txt": b"x" * 33,
        "limit.txt": b"x" * 32,
    }
    for path, data in sources.items():
        (tmp_path / path).write_bytes(data)
    with Engine(Config(max_file_size_bytes=32, analysis_workers=workers)) as engine:
        with engine.analyze_files(sources, root=tmp_path) as analysis:
            files = analysis.metadata().files
            assert [file.has_source for file in files] == [True, False, False, False, True]
            assert [file.source_bytes for file in files] == [0, 0, 0, 0, 32]
        with engine.analyze_files([], root=tmp_path) as empty:
            assert empty.metadata().files == ()


@pytest.mark.parametrize("path", ["../outside.txt", "/absolute.txt", "C:\\file.txt", ""])
def test_explicit_paths_cannot_escape_root(tmp_path, path):
    with Engine() as engine, pytest.raises(ValueError):
        engine.analyze_files([path], root=tmp_path)


def test_invalid_reads_do_not_poison_reused_engine(tmp_path):
    (tmp_path / "nested").mkdir()
    (tmp_path / "nested/valid.txt").write_text("valid source\n", encoding="utf-8")
    with Engine() as engine:
        for _ in range(5):
            with pytest.raises(ValueError, match="DuplicatePath"):
                engine.analyze_files(["nested/valid.txt", "nested/./valid.txt"], root=tmp_path)
            with pytest.raises(OSError, match="file ID 1"):
                engine.analyze_files(["nested/valid.txt", "missing.txt"], root=tmp_path)
            with pytest.raises(ValueError, match="InvalidPath"):
                engine.analyze_files(["nested"], root=tmp_path)
            with engine.analyze_files(["nested/valid.txt"], root=tmp_path) as analysis:
                assert "valid source" in engine.generate(analysis).content


@pytest.mark.parametrize("parent", [False, True])
def test_symlink_sources_are_rejected(tmp_path, parent):
    repository = tmp_path / "repository"
    outside = tmp_path / "outside"
    repository.mkdir()
    outside.mkdir()
    (outside / "private.txt").write_text("outside fixture\n", encoding="utf-8")
    if parent:
        symlink(repository / "linked", outside, directory=True)
        path = "linked/private.txt"
    else:
        symlink(repository / "linked.txt", outside / "private.txt")
        path = "linked.txt"
    with Engine() as engine, pytest.raises((ValueError, OSError)):
        engine.analyze_files([path], root=repository)


def test_parent_replaced_after_cli_validation_is_rejected(tmp_path, monkeypatch):
    from contextcraft.cli.inputs import Targets

    repository = tmp_path / "repository"
    repository.mkdir()
    parent = repository / "nested"
    parent.mkdir()
    (parent / "source.txt").write_text("inside\n", encoding="utf-8")
    outside = tmp_path / "outside"
    outside.mkdir()
    (outside / "source.txt").write_text("outside\n", encoding="utf-8")
    monkeypatch.chdir(repository)
    targets = Targets.parse((Path("nested/source.txt"),), None)
    parent.rename(repository / "original")
    symlink(parent, outside, directory=True)
    with Engine() as engine, pytest.raises(OSError):
        targets.analyze(engine, Config(), None)


@pytest.mark.skipif(not hasattr(os, "mkfifo"), reason="POSIX FIFOs required")
def test_fifo_sources_are_rejected(tmp_path):
    os.mkfifo(tmp_path / "pipe")
    with Engine() as engine, pytest.raises(ValueError, match="InvalidPath"):
        engine.analyze_files(["pipe"], root=tmp_path)
