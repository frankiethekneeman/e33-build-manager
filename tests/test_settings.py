import json
import shutil
from pathlib import Path

import pytest
from lupa.lua54 import LuaRuntime

_ROOT = Path(__file__).resolve().parents[1]


@pytest.fixture
def mod(tmp_path: Path) -> Path:
    return Path(shutil.copytree(_ROOT / "mod/BuildManager", tmp_path / "BuildManager"))


@pytest.fixture
def lua(mod: Path) -> LuaRuntime:
    runtime = LuaRuntime(unpack_returned_tuples=True)
    runtime.execute(f"package.path = [[{mod}/Scripts/?.lua;]] .. package.path")
    runtime.execute((_ROOT / "tests/fake_ue4ss.lua").read_text())

    def scan(folder: str) -> object:
        return runtime.table_from(sorted(str(path) for path in Path(folder).iterdir()))

    runtime.globals()["scan"] = scan
    runtime.execute(f'list_folder("Party", [[{mod}/Builds/Party]])')
    runtime.execute(f"dofile([[{mod}/Scripts/main.lua]]); start()")
    return runtime


def _set(mod: Path, party_builds: object) -> None:
    (mod / "settings.json").write_text(json.dumps({"partyBuilds": party_builds}))


def _toasts(lua: LuaRuntime) -> int:
    return int(str(lua.eval("#toasts")))


def _buttons_shown(lua: LuaRuntime) -> int:
    """Count what is on the party screen besides its own grid, leaving out the hidden."""
    lua.execute("shown_count = 0")
    lua.execute(
        "for i = 2, #party_root.children do "
        "if party_root.children[i].visibility ~= 1 then shown_count = shown_count + 1 end end"
    )
    return int(str(lua.eval("shown_count")))


def _keep_visibility(lua: LuaRuntime) -> None:
    lua.execute(
        "local add = party_root.AddChildToOverlay "
        "party_root.AddChildToOverlay = function(self, child) "
        "child.SetVisibility = function(_, value) child.visibility = value end "
        "return add(self, child) end"
    )


def test_party_builds_are_offered_when_nothing_is_set(lua: LuaRuntime) -> None:
    _keep_visibility(lua)
    lua.execute("show_party()")
    assert _buttons_shown(lua) == 1


def test_the_settings_file_is_written_when_first_wanted(lua: LuaRuntime, mod: Path) -> None:
    lua.execute("show_party()")
    assert json.loads((mod / "settings.json").read_text()) == {
        "partyBuilds": True,
        "loadedToast": True,
    }


def test_a_settings_file_is_never_written_over(lua: LuaRuntime, mod: Path) -> None:
    _set(mod, party_builds=False)
    lua.execute("show_party()")
    assert json.loads((mod / "settings.json").read_text()) == {"partyBuilds": False}


def test_party_builds_turned_off_add_no_button(lua: LuaRuntime, mod: Path) -> None:
    _set(mod, party_builds=False)
    lua.execute("show_party()")
    assert lua.eval("#party_root.children") == 1


@pytest.mark.parametrize(("then", "shown"), [(False, 0), (True, 1)], ids=["off", "on again"])
def test_a_change_takes_effect_the_next_time_the_screen_appears(
    lua: LuaRuntime, mod: Path, *, then: bool, shown: int
) -> None:
    _keep_visibility(lua)
    lua.execute("show_party(); leave_party()")
    _set(mod, party_builds=False)
    lua.execute("show_party(); leave_party()")
    _set(mod, party_builds=then)
    lua.execute("show_party()")
    assert _buttons_shown(lua) == shown


def test_the_key_of_a_hidden_button_opens_nothing(lua: LuaRuntime, mod: Path) -> None:
    lua.execute("show_party()")
    _set(mod, party_builds=False)
    lua.execute('click("Party Builds")')
    assert not str(lua.eval("popup_text()"))


def test_an_unreadable_settings_file_leaves_the_defaults(lua: LuaRuntime, mod: Path) -> None:
    _keep_visibility(lua)
    (mod / "settings.json").write_text("junk")
    lua.execute("show_party()")
    assert _buttons_shown(lua) == 1


def test_the_title_screen_says_the_mod_is_loaded(lua: LuaRuntime) -> None:
    lua.execute("show_title()")
    assert lua.eval("toasts[1]") == "Build Manager loaded"


def test_coming_back_to_the_title_screen_does_not_say_so_again(lua: LuaRuntime) -> None:
    lua.execute("show_title(); show_title()")
    assert _toasts(lua) == 1


def test_the_toast_can_be_turned_off(lua: LuaRuntime, mod: Path) -> None:
    (mod / "settings.json").write_text('{"loadedToast": false}')
    lua.execute("show_title()")
    assert _toasts(lua) == 0


def test_a_settings_file_that_does_not_mention_the_toast_leaves_it_on(
    lua: LuaRuntime, mod: Path
) -> None:
    _set(mod, party_builds=True)
    lua.execute("show_title()")
    assert _toasts(lua) == 1


def test_no_other_level_is_watched_for_a_title_screen(lua: LuaRuntime) -> None:
    before = lua.eval("registrations")
    lua.execute('enter_world("WorldMap/Level_WorldMap.Level_WorldMap")')
    assert lua.eval("registrations") == before


def test_the_toast_is_at_the_top_in_the_middle(lua: LuaRuntime) -> None:
    lua.execute("show_title()")
    assert lua.eval("toast_anchor.X == 0.5 and toast_anchor.Y == 0")


def test_the_toast_stays_up_long_enough_to_be_read(lua: LuaRuntime) -> None:
    lua.execute("show_title()")
    assert lua.eval("toast_seconds") == 5
