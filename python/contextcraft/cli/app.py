"""Click options and orchestration around the public Python SDK."""

from __future__ import annotations

from collections import Counter
from pathlib import Path
from typing import Any

import click

from .. import ContextCraftError, Engine, __version__
from . import output, settings
from .inputs import Targets


@click.command(context_settings={"help_option_names": ["-h", "--help"]})
@click.version_option(__version__, "-V", "--version", message="contextcraft %(version)s")
@click.argument("paths", nargs=-1, type=click.Path(exists=True, path_type=Path))
@click.option(
    "--budget",
    "-b",
    "budget_tokens",
    type=click.IntRange(min=1),
    help="Complete output token budget (default: 16000).",
)
@click.option("--focus", "focus_query", help="Rank context for a task or question.")
@click.option("--focus-file", "focus_files", multiple=True, help="Favor a path or glob.")
@click.option(
    "--tier",
    "max_tier",
    type=click.Choice(["tree", "sigs", "skel", "full"]),
    help="Maximum detail (default: full).",
)
@click.option(
    "--format",
    "-f",
    "output_format",
    type=click.Choice(["markdown", "json", "xml"]),
    help="Output format (default: markdown).",
)
@click.option(
    "--encoding",
    "tokenizer_encoding",
    type=click.Choice(["cl100k_base", "o200k_base"]),
    help="Tokenizer (default: cl100k_base).",
)
@click.option(
    "--output",
    "-o",
    "destination",
    type=click.Path(path_type=Path),
    help="Write atomically to a file, or - for stdout.",
)
@click.option(
    "--jobs",
    "-j",
    "analysis_workers",
    type=click.IntRange(0, 8),
    help="Workers: 0 auto, 1 serial, up to 8.",
)
@click.option(
    "--exclude", "exclude_patterns", multiple=True, help="Exclude a .gitignore-style pattern."
)
@click.option(
    "--max-file-size",
    "max_file_size_bytes",
    type=settings.size,
    help="Source limit in bytes or size units (default: 16MiB).",
)
@click.option(
    "--include-dir",
    "include_directories",
    multiple=True,
    help="C/C++ include root relative to the repository.",
)
@click.option(
    "--gitignore/--no-gitignore",
    "respect_gitignore",
    default=None,
    help="Respect .gitignore and .ignore rules (default: enabled).",
)
@click.option(
    "--default-excludes/--no-default-excludes",
    "use_default_excludes",
    default=None,
    help="Apply common and language exclusions (default: enabled).",
)
@click.option(
    "--hidden/--no-hidden",
    "include_hidden",
    default=None,
    help="Include hidden paths (default: enabled).",
)
@click.option(
    "--secrets",
    "secret_mode",
    type=click.Choice(["redact", "block", "off"]),
    help="Secret protection (default: redact).",
)
@click.option("--secret-allow", multiple=True, help="Exempt a repository-relative path.")
@click.option(
    "--config",
    "config_path",
    type=click.Path(dir_okay=False, path_type=Path),
    help="Load a JSON configuration file.",
)
@click.option("--no-config", is_flag=True, help="Skip automatic .contextcraft.json loading.")
@click.option("--playground", is_flag=True, help="Serve the browser playground.")
@click.option(
    "--port", type=click.IntRange(0, 65535), help="Playground port, 0 chooses an available port."
)
@click.option("--no-open", is_flag=True, help="Print the playground URL without opening a browser.")
@click.option(
    "--stats", "-s", is_flag=True, help="Print token, file, graph, and tier counts to stderr."
)
@click.option("--quiet", "-q", is_flag=True, help="Suppress protection notices.")
def command(
    paths: tuple[Path, ...],
    destination: Path | None,
    config_path: Path | None,
    no_config: bool,
    playground: bool,
    port: int | None,
    no_open: bool,
    stats: bool,
    quiet: bool,
    **overrides: Any,
) -> None:
    """Build ranked repository context under an exact token budget.

    Supply one directory or multiple repository-relative files. With no paths,
    scan the current directory. Artifact output goes to stdout by default.
    """
    if (port is not None or no_open) and not playground:
        raise click.UsageError("--port and --no-open require --playground")
    output_path = None if destination is None or str(destination) == "-" else destination
    try:
        targets = Targets.parse(paths, output_path)
        config = settings.load(targets.root, config_path, no_config, overrides)
        with Engine(config) as engine, targets.analyze(engine, config, output_path) as analysis:
            artifact = engine.generate(analysis)
            if artifact.findings and not quiet:
                click.echo(
                    f"Protected {len(artifact.findings)} potential secrets or sensitive files.",
                    err=True,
                )
            if output_path is not None:
                output.write(output_path, artifact.content)
            elif destination is not None or not playground:
                with click.open_file("-", "wb") as stream:
                    stream.write(artifact.content.encode("utf-8"))
                    stream.flush()
            if stats:
                metadata = analysis.metadata()
                counts = Counter(artifact.selection)
                tiers = "; ".join(
                    f"{tier.upper()}={counts[tier]}" for tier in ("tree", "sigs", "skel", "full")
                )
                click.echo(
                    f"{artifact.tokens}/{config.budget_tokens} tokens; {len(metadata.files)} files; "
                    f"{metadata.project_count} projects; {len(metadata.edges)} edges; {tiers}",
                    err=True,
                )
            if playground:
                from .playground import serve

                serve(engine, analysis, artifact, config, port or 0, not no_open)
    except BrokenPipeError:
        raise
    except (OSError, ValueError, TypeError, ContextCraftError) as error:
        raise click.ClickException(str(error)) from error
