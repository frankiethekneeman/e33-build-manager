"""A type that checks nothing says why it has to.

`any`, `UObject` and a bare `table` are for where the engine guarantees little, and for input
that is still being checked. Each use carries an `Unchecked:` line giving its reason.
"""

import re
from pathlib import Path

import pytest

_ROOT = Path(__file__).resolve().parents[1]
_TYPED = sorted(
    path
    for folder in ("mod/BuildManager/Scripts", "meta")
    for path in (_ROOT / folder).rglob("*.lua")
    if "vendor" not in path.parts
)
_ANNOTATION = re.compile(
    r"---@(?:(?:param|field|alias|cast) +\S+|return|type) +(.*)|--\[=*\[@as +(.*?)\]=*\]"
)
_LOOSE = re.compile(r"\bany\b|\bUObject\b|\btable\b(?!<)")


def _type_of(text: str) -> str:
    """Cut the description off an annotation: a type ends at a space outside brackets."""
    depth = 0
    for index, character in enumerate(text):
        depth += (character in "<({[") - (character in ">)}]")
        if character == " " and depth == 0 and not text[:index].endswith((":", ",", "|")):
            return text[:index]
    return text


def _has_reason(lines: list[str], index: int) -> bool:
    """Look above for the reason. A field's is its own, not one for the whole class."""
    own = lines[index].lstrip().startswith("---@field")
    while index > 0 and lines[index - 1].lstrip().startswith("--"):
        index -= 1
        line = lines[index].lstrip()
        if line.startswith("--- Unchecked: "):
            return True
        if own and line.startswith("---@"):
            break
    return False


def _unexplained(source: str) -> list[str]:
    """List the loose types that give no reason, by the line they are on."""
    lines = source.split("\n")
    found = []
    for index, line in enumerate(lines):
        annotation = _ANNOTATION.search(line)
        if not annotation:
            continue
        # A method takes its own class, which says nothing loose about what it is given.
        kind = _type_of(annotation[1] or annotation[2]).replace("self: UObject", "self")
        if _LOOSE.search(kind) and not _has_reason(lines, index):
            found.append(f"{index + 1}: {line.strip()}")
    return found


@pytest.mark.parametrize("kind", ["any", "UObject", "table", "table<string, any>", "fun(): any"])
def test_a_loose_type_with_no_reason_is_reported(kind: str) -> None:
    assert _unexplained(f"---@param a {kind} what it is")


def test_a_loose_type_with_a_reason_above_it_is_allowed() -> None:
    assert _unexplained("--- Unchecked: the engine does not say.\n---@return any") == []


def test_one_fields_reason_does_not_excuse_the_next() -> None:
    source = "---@class C\n--- Unchecked: why.\n---@field a any\n---@field b any"
    assert _unexplained(source) == ["4: ---@field b any"]


@pytest.mark.parametrize("path", _TYPED, ids=lambda path: path.name)
def test_every_loose_type_in_a_file_says_why(path: Path) -> None:
    assert _unexplained(path.read_text(encoding="utf-8")) == []
