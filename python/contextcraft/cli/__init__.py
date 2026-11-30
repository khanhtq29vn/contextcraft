"""Optional Python command line interface."""


def main() -> int:
    try:
        from .app import command
    except ModuleNotFoundError as error:
        if error.name != "click":
            raise
        import sys

        print("Install the CLI with: pip install 'contextcraft-ai[cli]'", file=sys.stderr)
        return 2

    import click

    try:
        # Preserve literal paths and option patterns on Windows, including -o [a].json.
        command.main(prog_name="contextcraft", standalone_mode=False, windows_expand_args=False)
    except click.ClickException as error:
        error.show()
        return error.exit_code
    except BrokenPipeError:
        return 141
    except (click.Abort, KeyboardInterrupt):
        return 130
    return 0
