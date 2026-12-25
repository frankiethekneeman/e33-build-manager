#!/usr/bin/env bash
# Everything CI runs.
set -euo pipefail
cd "$(dirname "$0")"

uv sync --locked --quiet
stylua --check mod meta tests
# Tests are left out (.luarc.json): the stand-in game exists to define globals.
lua-language-server --check="$PWD" --checklevel=Information --logpath="$(mktemp -d)"
uv run ruff check .
uv run ruff format --check .
uv run mypy
uv run pytest
uv run python tools/release.py
uv run python tools/nexus.py
