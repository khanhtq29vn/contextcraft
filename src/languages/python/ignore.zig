//! Default exclusions for Python dependencies and generated files.

pub const patterns =
    \\**/uv.lock
    \\**/poetry.lock
    \\**/pdm.lock
    \\**/Pipfile.lock
    \\**/pixi.lock
    \\**/conda-lock.yml
    \\**/conda-lock.yaml
    \\**/__pycache__/
    \\**/*.pyc
    \\**/*.pyo
    \\**/.pytest_cache/
    \\**/.mypy_cache/
    \\**/.pytype/
    \\**/.pyre/
    \\**/.ruff_cache/
    \\**/.tox/
    \\**/.nox/
    \\**/*.egg-info/
    \\**/*.egg
    \\**/*.whl
    \\**/.coverage
    \\**/.coverage.*
    \\**/htmlcov/
    \\**/.venv/
;
