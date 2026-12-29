"""The build file formats: their schemas, and the guide that describes them."""

import json
import re
from pathlib import Path

import pytest
from jsonschema import Draft7Validator
from lupa.lua54 import LuaRuntime

_ROOT = Path(__file__).resolve().parents[1]
_MOD = _ROOT / "mod/BuildManager"
_GUIDE = _ROOT / "docs/builds.md"
_PUBLISHED = "https://raw.githubusercontent.com/frankiethekneeman/e33-build-manager"
_JSON_BLOCK = re.compile(r"^```json\n(.*?)^```", re.MULTILINE | re.DOTALL)


def _schema(kind: str) -> dict[str, object]:
    text = (_ROOT / f"schema/{kind}.schema.json").read_text(encoding="utf-8")
    schema: dict[str, object] = json.loads(text)
    return schema


def _accepts(kind: str, document: object) -> bool:
    return Draft7Validator(_schema(kind)).is_valid(document)


def _build(**loadout: object) -> dict[str, object]:
    lists: dict[str, object] = {"pictos": [], "luminas": [], "skills": []}
    return {"name": "Boss", "character": "Lune", "loadout": lists | loadout}


@pytest.mark.parametrize("kind", ["build", "party", "catalog"])
def test_a_schema_is_itself_well_formed(kind: str) -> None:
    Draft7Validator.check_schema(_schema(kind))


@pytest.mark.parametrize(
    ("kind", "file"), [("build", "Everyone/empty.json"), ("party", "Party/empty.json")]
)
def test_a_shipped_file_matches_the_schema_it_points_at(kind: str, file: str) -> None:
    path = _MOD / "Builds" / file
    document = json.loads(path.read_text(encoding="utf-8"))
    assert document["$schema"] == f"{_PUBLISHED}/{{ref}}/schema/{kind}.schema.json"
    assert _accepts(kind, document)


@pytest.mark.parametrize(
    "document",
    [
        _build(weapon="Sword"),
        _build(),
        {"name": "Empty", "loadout": {"pictos": [], "luminas": [], "skills": []}},
    ],
    ids=["with a weapon", "keeping the weapon held", "for everyone"],
)
def test_the_build_schema_accepts(document: object) -> None:
    assert _accepts("build", document)


@pytest.mark.parametrize(
    "document",
    [
        _build(pictos=["A", "B", "C", "D"]),
        _build(skills=["A", "B", "C", "D", "E", "F", "G"]),
        _build(luminas=["A", "A"]),
        _build(weapons="Sword"),
        _build() | {"charcter": "Lune"},
        {"name": "Boss", "loadout": {"pictos": [], "luminas": []}},
        {"loadout": {"pictos": [], "luminas": [], "skills": []}},
    ],
    ids=[
        "four Pictos",
        "seven skills",
        "a repeat",
        "a misspelled list",
        "a misspelled field",
        "a missing list",
        "no name",
    ],
)
def test_the_build_schema_refuses(document: object) -> None:
    assert not _accepts("build", document)


@pytest.mark.parametrize(
    "document",
    [
        {"name": "Boss"},
        {"name": "Boss", "builds": {}},
        {"name": "Boss", "builds": {"Lune": "Boss"}, "everyone": "Boss"},
    ],
    ids=["naming no builds", "with an empty list", "with both kinds"],
)
def test_the_party_schema_refuses(document: object) -> None:
    assert not _accepts("party", document)


def _examples() -> list[dict[str, object]]:
    blocks = _JSON_BLOCK.findall(_GUIDE.read_text(encoding="utf-8"))
    return [json.loads(block) for block in blocks]


def test_the_guide_shows_both_kinds_of_file() -> None:
    assert {"loadout" in example for example in _examples()} == {True, False}


@pytest.mark.parametrize("example", _examples() if _GUIDE.exists() else [])
def test_an_example_in_the_guide_matches_its_schema(example: dict[str, object]) -> None:
    assert _accepts("build" if "loadout" in example else "party", example)


@pytest.mark.parametrize(
    "example", [one for one in (_examples() if _GUIDE.exists() else []) if "loadout" in one]
)
def test_the_mod_reads_a_build_shown_in_the_guide(
    tmp_path: Path, example: dict[str, object]
) -> None:
    folder = tmp_path / str(example.get("character", "Everyone"))
    folder.mkdir()
    path = folder / "example.json"
    path.write_text(json.dumps(example))
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(f"package.path = [[{_MOD / 'Scripts'}/?.lua;]] .. package.path")
    lua.execute(f"_, _, name = require('load').read([[{path}]])")
    assert lua.eval("name") == example["name"]


def test_the_guides_examples_point_at_the_schemas_of_this_version() -> None:
    version = (_MOD / "version.txt").read_text(encoding="utf-8").strip()
    assert {example["$schema"] for example in _examples()} == {
        f"{_PUBLISHED}/v{version}/schema/{kind}.schema.json" for kind in ("build", "party")
    }
