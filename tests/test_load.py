import json
from pathlib import Path
from typing import TypedDict

import pytest
from lupa.lua54 import LuaError, LuaRuntime

_MOD = Path(__file__).resolve().parents[1] / "mod/BuildManager"


class Build(TypedDict, total=False):
    name: str
    character: str
    loadout: dict[str, object]


def _build() -> Build:
    loadout: dict[str, object] = {"weapon": "Sword", "pictos": [], "luminas": ["A"], "skills": []}
    return {"name": "Test", "character": "Lune", "loadout": loadout}


@pytest.fixture
def lua() -> LuaRuntime:
    runtime = LuaRuntime(unpack_returned_tuples=True)
    runtime.execute(f"package.path = [[{_MOD / 'Scripts'}/?.lua;]] .. package.path")
    runtime.execute(f"load_build = dofile([[{_MOD / 'Scripts/load.lua'}]]).read")
    return runtime


def _load(lua: LuaRuntime, path: Path) -> str:
    """Load a build and summarise what came back."""
    lua.execute(f"character, loadout, name = load_build([[{path}]])")
    return str(lua.eval("name .. ':' .. tostring(character) .. ':' .. tostring(loadout.weapon)"))


def _write(folder: Path, document: object) -> Path:
    folder.mkdir()
    path = folder / "test.json"
    path.write_text(json.dumps(document))
    return path


def test_load_build_returns_character_loadout_and_name(lua: LuaRuntime, tmp_path: Path) -> None:
    assert _load(lua, _write(tmp_path / "Lune", _build())) == "Test:Lune:Sword"


@pytest.mark.parametrize("missing", ["name", "character", "loadout"])
def test_load_build_rejects_a_file_missing_a_part(
    lua: LuaRuntime, tmp_path: Path, missing: str
) -> None:
    build = {key: value for key, value in _build().items() if key != missing}
    with pytest.raises(LuaError, match=missing):
        _load(lua, _write(tmp_path / "Lune", build))


@pytest.mark.parametrize("missing", ["pictos", "luminas", "skills"])
def test_load_build_rejects_an_incomplete_loadout(
    lua: LuaRuntime, tmp_path: Path, missing: str
) -> None:
    build = _build()
    del build["loadout"][missing]
    with pytest.raises(LuaError, match=missing):
        _load(lua, _write(tmp_path / "Lune", build))


@pytest.mark.parametrize("key", ["pictos", "luminas", "skills"])
@pytest.mark.parametrize("value", [[5], ["A", None, "B"], {"first": "A"}])
def test_load_build_rejects_a_list_holding_more_than_names(
    lua: LuaRuntime, tmp_path: Path, key: str, value: object
) -> None:
    build = _build()
    build["loadout"][key] = value
    with pytest.raises(LuaError, match=f"names in {key}"):
        _load(lua, _write(tmp_path / "Lune", build))


def test_load_build_rejects_a_build_in_another_characters_folder(
    lua: LuaRuntime, tmp_path: Path
) -> None:
    with pytest.raises(LuaError, match="Sciel folder"):
        _load(lua, _write(tmp_path / "Sciel", _build()))


def test_load_build_names_the_file_it_cannot_open(lua: LuaRuntime, tmp_path: Path) -> None:
    with pytest.raises(LuaError, match=r"cannot open .*absent\.json"):
        _load(lua, tmp_path / "absent.json")


def test_the_shipped_build_for_everyone_loads(lua: LuaRuntime) -> None:
    assert _load(lua, _MOD / "Builds/Everyone/empty.json") == "Empty:nil:nil"


def test_the_shipped_party_build_dresses_everyone_in_the_shipped_build() -> None:
    party = json.loads((_MOD / "Builds/Party/empty.json").read_text())
    build = json.loads((_MOD / "Builds/Everyone/empty.json").read_text())
    assert party["everyone"] == build["name"]


def test_load_build_accepts_a_build_without_a_weapon(lua: LuaRuntime, tmp_path: Path) -> None:
    build = _build()
    del build["loadout"]["weapon"]
    assert _load(lua, _write(tmp_path / "Lune", build)) == "Test:Lune:nil"
