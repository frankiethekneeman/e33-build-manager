"""Every parameter in the mod's Lua is documented.

The language server holds a function that has some annotations to having them all, but lets
one with none at all through. This closes that gap. Neither says whether a comment is any good.
"""

import re
from pathlib import Path

import pytest

_SCRIPTS = Path(__file__).resolve().parents[1] / "mod/BuildManager/Scripts"
# What is vendored is somebody else's, carried as it came.
_OURS = sorted(path for path in _SCRIPTS.rglob("*.lua") if "vendor" not in path.parts)
_FUNCTION = re.compile(r"\s*(?:return function|(?:local )?function ([\w.]+))\s*\(([^)]*)\)")


def _comment_above(lines: list[str], index: int) -> str:
    start = index
    while start > 0 and lines[start - 1].lstrip().startswith("--"):
        start -= 1
    return "\n".join(line.strip() for line in lines[start:index])


def _is_handler(lines: list[str], name: str) -> bool:
    """Say whether the function goes in a table that is declared to hold functions of one kind."""
    table = name.split(".", maxsplit=1)[0]
    return any(
        line.startswith(f"local {table} = ") and "fun(" in _comment_above(lines, index)
        for index, line in enumerate(lines)
    )


def _undocumented(source: str) -> list[str]:
    """List each parameter with no `---@param` line, as "function(parameter)"."""
    lines = source.split("\n")
    missing = []
    for index, line in enumerate(lines):
        found = _FUNCTION.match(line)
        if not found or _is_handler(lines, found[1] or ""):
            continue
        comment = _comment_above(lines, index)
        for parameter in filter(None, (part.strip() for part in found[2].split(","))):
            documented = re.search(
                rf"^---@param {re.escape(parameter)}\??\s", comment, re.MULTILINE
            )
            if parameter != "_" and not documented:
                missing.append(f"{found[1] or 'return function'}({parameter})")
    return missing


def test_a_parameter_without_a_param_line_is_reported() -> None:
    source = "---@param a string\nlocal function f(a, b)\nend"
    assert _undocumented(source) == ["f(b)"]


def test_a_handler_is_documented_by_the_type_of_its_table() -> None:
    source = "---@type table<string, fun(a: string)>\nlocal T = {}\nfunction T.f(a)\nend"
    assert _undocumented(source) == []


@pytest.mark.parametrize("script", _OURS, ids=lambda path: path.name)
def test_every_parameter_in_a_script_is_documented(script: Path) -> None:
    assert _undocumented(script.read_text(encoding="utf-8")) == []
