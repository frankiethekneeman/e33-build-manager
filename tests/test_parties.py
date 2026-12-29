import json
import shutil
from pathlib import Path

import pytest
from lupa.lua54 import LuaRuntime

_ROOT = Path(__file__).resolve().parents[1]


@pytest.fixture
def mod(tmp_path: Path) -> Path:
    """Copy the mod, leaving it no builds but the ones a test writes."""
    made = Path(shutil.copytree(_ROOT / "mod/BuildManager", tmp_path / "BuildManager"))
    shutil.rmtree(made / "Builds")
    return made


def _build(mod: Path, character: str, *, weapon: str, pictos: list[str], stem: str = "a") -> None:
    folder = mod / "Builds" / character
    folder.mkdir(parents=True, exist_ok=True)
    loadout = {"weapon": weapon, "pictos": pictos, "luminas": [], "skills": ["Immolation"]}
    build = {"name": "Boss", "character": character, "loadout": loadout}
    (folder / f"{stem}.json").write_text(json.dumps(build))


def _party(mod: Path, content: object = None) -> None:
    folder = mod / "Builds/Party"
    folder.mkdir(parents=True, exist_ok=True)
    if content is None:
        content = {"name": "Big fight", "builds": {"Lune": "Boss", "Sciel": "Boss"}}
    text = content if isinstance(content, str) else json.dumps(content)
    (folder / "boss.json").write_text(text)


def _swap(mod: Path) -> None:
    """Two builds that trade the Pictos the two characters have on."""
    _build(mod, "Lune", weapon="Lunerim", pictos=["Dodge"])
    _build(mod, "Sciel", weapon="Scythe", pictos=["AutoShell"])
    _party(mod)


@pytest.fixture
def lua(mod: Path) -> LuaRuntime:
    runtime = LuaRuntime(unpack_returned_tuples=True)
    runtime.execute(f"package.path = [[{mod}/Scripts/?.lua;]] .. package.path")
    runtime.execute((_ROOT / "tests/fake_ue4ss.lua").read_text())

    def scan(folder: str) -> object:
        return runtime.table_from(sorted(str(path) for path in Path(folder).iterdir()))

    def make_directory(path: str) -> None:
        Path(path).mkdir(parents=True, exist_ok=True)

    runtime.globals()["scan"] = scan
    runtime.globals()["make_directory"] = make_directory
    runtime.execute('sciel_worn.pictos[0] = "Dodge"')
    return runtime


def _start(lua: LuaRuntime, mod: Path) -> None:
    for folder in (mod / "Builds").iterdir():
        lua.execute(f'list_folder("{folder.name}", [[{folder}]])')
    lua.execute(f"dofile([[{mod}/Scripts/main.lua]]); start()")


def _open(lua: LuaRuntime, mod: Path) -> None:
    _start(lua, mod)
    lua.execute('show_party(); click("Party Builds")')


def _worn(lua: LuaRuntime) -> tuple[str, str]:
    return str(lua.eval("pictos[0]")), str(lua.eval("sciel_worn.pictos[0]"))


def test_the_party_screen_gets_one_button(lua: LuaRuntime, mod: Path) -> None:
    _swap(mod)
    _start(lua, mod)
    lua.execute("show_party(); show_party()")
    # The screen's grid and our row, which holds the export prompt and Party Builds.
    assert lua.eval("#party_root.children") == 2
    assert lua.eval("#party_root.children[2].children") == 2


def test_controller_focus_skips_the_party_button(lua: LuaRuntime, mod: Path) -> None:
    _swap(mod)
    _start(lua, mod)
    lua.execute("show_party()")
    assert lua.eval("party_root.children[2].children[2].InnerButton.focusable") is False


def test_the_list_offers_the_party_builds_by_name(lua: LuaRuntime, mod: Path) -> None:
    _swap(mod)
    _open(lua, mod)
    shown = str(lua.eval("popup_text()"))
    assert "Party Builds" in shown
    assert "Big fight" in shown


def test_pictos_can_change_hands_within_the_party(lua: LuaRuntime, mod: Path) -> None:
    _swap(mod)
    _open(lua, mod)
    lua.execute('click("Big fight")')
    assert _worn(lua) == ("Dodge", "AutoShell")
    assert lua.eval("weapon") == "Lunerim"
    assert lua.eval("open_window.active") is False
    assert lua.eval("cards_redrawn") == 5


def test_a_character_the_file_does_not_name_is_left_alone(lua: LuaRuntime, mod: Path) -> None:
    _build(mod, "Lune", weapon="Lunerim", pictos=["Fresh"])
    _party(mod, {"name": "Solo", "builds": {"Lune": "Boss"}})
    _open(lua, mod)
    lua.execute('click("Solo")')
    assert _worn(lua) == ("Fresh", "Dodge")


@pytest.mark.parametrize(
    ("party", "problem"),
    [
        ("junk", "rejected boss.json"),
        ({"builds": {"Lune": "Boss"}}, "needs a name"),
        ({"name": "x", "builds": {}}, "needs builds"),
        ({"name": "x", "builds": {"Lune": "Gone"}}, "Lune has no build called Gone"),
        ({"name": "x", "builds": {"Sciel": "Boss"}}, "Sciel has no build called Boss"),
        ({"name": "x", "builds": {"Nobody": "Boss"}}, "you have no character called Nobody"),
        (
            {"name": "x", "builds": {"Lune": "Boss", "Maelle": "Boss"}},
            "you have no character called Maelle",
        ),
        ({"name": "x", "builds": {"Lune": "Boss"}}, "Picto Dodge is worn by Sciel"),
    ],
    ids=["junk", "no name", "no builds", "no such build", "no folder", "nobody", "absent", "worn"],
)
def test_a_party_build_with_a_problem_is_not_offered(
    lua: LuaRuntime, mod: Path, party: object, problem: str
) -> None:
    _build(mod, "Lune", weapon="Lunerim", pictos=["Dodge"])
    _build(mod, "Maelle", weapon="Lunerim", pictos=[])
    _party(mod, party)
    _open(lua, mod)
    assert str(lua.eval("popup_text()")).startswith("Party Builds\n0\n1\nNew Party Build")
    assert problem in str(lua.eval('table.concat(lines, "\\n")'))


def test_two_members_cannot_want_the_same_picto(lua: LuaRuntime, mod: Path) -> None:
    _build(mod, "Lune", weapon="Lunerim", pictos=["Fresh"])
    _build(mod, "Sciel", weapon="Scythe", pictos=["Fresh"])
    _party(mod)
    _open(lua, mod)
    assert "Picto Fresh is wanted by Lune and Sciel" in str(lua.eval('table.concat(lines, "\\n")'))


def test_a_broken_build_still_keeps_its_name_from_a_shared_one(lua: LuaRuntime, mod: Path) -> None:
    _build(mod, "Lune", weapon="Lunerim", pictos=[""])
    own = mod / "Builds/Lune/a.json"
    own.write_text(own.read_text().replace('[""]', "[5]"))
    shared = mod / "Builds/Everyone"
    shared.mkdir()
    loadout: dict[str, list[str]] = {"pictos": [], "luminas": [], "skills": []}
    (shared / "a.json").write_text(json.dumps({"name": "Boss", "loadout": loadout}))
    _start(lua, mod)
    assert lua.eval('#require("offered")("Lune")') == 1


def test_two_builds_of_the_same_name_are_refused(lua: LuaRuntime, mod: Path) -> None:
    _swap(mod)
    _build(mod, "Lune", weapon="Potierim", pictos=[], stem="b")
    _open(lua, mod)
    assert "more than one build called Boss" in str(lua.eval('table.concat(lines, "\\n")'))


def test_nothing_changes_if_a_build_went_bad_while_the_list_was_up(
    lua: LuaRuntime, mod: Path
) -> None:
    _swap(mod)
    _open(lua, mod)
    _build(mod, "Sciel", weapon="Nothing", pictos=[])
    lua.execute('click("Big fight")')
    assert _worn(lua) == ("AutoShell", "Dodge")


@pytest.mark.parametrize("leave", ['click("Back")', "leave_party()", 'click("Party Builds")'])
def test_the_party_list_closes_without_changing_anything(
    lua: LuaRuntime, mod: Path, leave: str
) -> None:
    _swap(mod)
    _open(lua, mod)
    lua.execute(leave)
    assert lua.eval("open_window.active") is False
    assert _worn(lua) == ("AutoShell", "Dodge")


def test_the_party_list_takes_focus_for_keys(lua: LuaRuntime, mod: Path) -> None:
    _swap(mod)
    _open(lua, mod)
    assert lua.eval("focused == buttons[#buttons - 1] or focused ~= nil")


def test_failed_party_builds_show_why(lua: LuaRuntime, mod: Path) -> None:
    _swap(mod)
    (mod / "Builds/Party/bad.json").write_text('{"name": "x", "builds": {"Lune": "Gone"}}')
    _open(lua, mod)
    lua.execute('click("Failed Loads (1)"); frames()')
    shown = str(lua.eval("popup_text()"))
    assert "Party Failed Loads" in shown
    assert "bad.json\nLune has no build called Gone" in shown
    lua.execute('click("Back"); frames()')
    assert "Big fight" in str(lua.eval("popup_text()"))


def test_leaving_the_party_screen_closes_the_failed_loads(lua: LuaRuntime, mod: Path) -> None:
    _party(mod, "junk")
    _open(lua, mod)
    lua.execute('click("Failed Loads (1)"); frames(); leave_party()')
    assert lua.eval("open_window.active") is False


def test_one_build_can_dress_everyone(lua: LuaRuntime, mod: Path) -> None:
    folder = mod / "Builds/Everyone"
    folder.mkdir(parents=True)
    loadout: dict[str, object] = {"pictos": [], "luminas": [], "skills": []}
    (folder / "empty.json").write_text(json.dumps({"name": "Empty", "loadout": loadout}))
    _party(mod, {"name": "Eraser", "everyone": "Empty"})
    _open(lua, mod)
    lua.execute('click("Eraser")')
    assert _worn(lua) == ("None", "None")
    assert lua.eval("weapon") == "Potierim"
    assert lua.eval("sciel_worn.weapon") == "Scythe"


def test_a_party_file_cannot_have_both_forms(lua: LuaRuntime, mod: Path) -> None:
    _party(mod, {"name": "x", "everyone": "Boss", "builds": {"Lune": "Boss"}})
    _open(lua, mod)
    assert "not both" in str(lua.eval('table.concat(lines, "\\n")'))


def _new_party(lua: LuaRuntime, mod: Path, name: str | None = None) -> None:
    """Open the list, start a new party build, type a name if given, and confirm."""
    _open(lua, mod)
    lua.execute('click("New Party Build")')
    if name is not None:
        lua.execute(f"type_name([[{name}]])")
    lua.execute('click("Confirm"); frames()')


def _written(mod: Path) -> list[str]:
    return sorted(str(path.relative_to(mod / "Builds")) for path in mod.glob("Builds/*/*.json"))


def _own(mod: Path, character: str, name: str, stem: str) -> None:
    folder = mod / "Builds" / character
    folder.mkdir(parents=True, exist_ok=True)
    loadout: dict[str, object] = {"pictos": [], "luminas": [], "skills": []}
    build = {"name": name, "character": character, "loadout": loadout}
    (folder / f"{stem}.json").write_text(json.dumps(build))


def _shared(mod: Path, name: str) -> None:
    folder = mod / "Builds/Everyone"
    folder.mkdir(parents=True, exist_ok=True)
    loadout: dict[str, object] = {"pictos": [], "luminas": [], "skills": []}
    (folder / "shared.json").write_text(json.dumps({"name": name, "loadout": loadout}))


@pytest.fixture
def empty(lua: LuaRuntime, mod: Path) -> LuaRuntime:
    """A game with no builds at all."""
    (mod / "Builds/Party").mkdir(parents=True)
    return lua


def test_a_new_party_build_saves_a_build_for_every_character(empty: LuaRuntime, mod: Path) -> None:
    _new_party(empty, mod, "Boss")
    assert _written(mod) == ["Lune/boss.json", "Party/boss.json", "Sciel/boss.json"]


def test_a_new_party_build_holds_what_each_character_has_on(empty: LuaRuntime, mod: Path) -> None:
    _new_party(empty, mod, "Boss")
    saved = json.loads((mod / "Builds/Sciel/boss.json").read_text())
    assert (saved["loadout"]["weapon"], saved["loadout"]["pictos"]) == ("Scythe", ["Dodge"])


def test_a_new_party_build_names_each_characters_build(empty: LuaRuntime, mod: Path) -> None:
    _new_party(empty, mod, "Boss")
    saved = json.loads((mod / "Builds/Party/boss.json").read_text())
    assert (saved["name"], saved["builds"]) == ("Boss", {"Lune": "Boss", "Sciel": "Boss"})


def test_a_new_party_build_is_listed_at_once(empty: LuaRuntime, mod: Path) -> None:
    # The fake starts Lune with a Lumina and a skill no player could have equipped.
    empty.execute("learnt.OldLumina = true; costs.OldLumina = 1; unlocked[1].SkillType = 1")
    _new_party(empty, mod, "Boss")
    assert str(empty.eval("popup_text()")).startswith("Party Builds\n1\n1\nBoss\n")


def test_a_new_party_build_is_offered_a_name_nobody_uses(empty: LuaRuntime, mod: Path) -> None:
    _own(mod, "Sciel", "Party 1", "a")
    _open(empty, mod)
    empty.execute('click("New Party Build")')
    assert empty.eval("typed()") == "Party 2"


@pytest.mark.parametrize(
    ("name", "reason"),
    [
        ("Mine", 'Sciel already has a build called "Mine"'),
        ("Ours", 'There is already a shared build called "Ours"'),
        ("Big fight", 'There is already a party build called "Big fight"'),
        ("  ", "A party build needs a name"),
    ],
    ids=["a character's", "shared", "party", "blank"],
)
def test_a_party_build_name_that_cannot_be_used_says_why(
    lua: LuaRuntime, mod: Path, name: str, reason: str
) -> None:
    _own(mod, "Sciel", "Mine", "a")
    _shared(mod, "Ours")
    _party(mod, {"name": "Big fight", "builds": {"Lune": "Gone"}})
    _open(lua, mod)
    lua.execute(f'click("New Party Build"); type_name("{name}")')
    assert (lua.eval("typed()"), lua.eval("toasts[#toasts]")) == ("Party 1", reason)


def test_no_build_is_saved_unless_all_of_them_can_be(empty: LuaRuntime, mod: Path) -> None:
    empty.execute("sciel_worn.weapon = nil")
    _new_party(empty, mod, "Boss")
    assert _written(mod) == []


def _delete_party(lua: LuaRuntime, mod: Path) -> None:
    """A party build "Boss" among builds of other names; ask to delete it."""
    _own(mod, "Lune", "Boss", "a")
    _own(mod, "Lune", "boss", "b")
    _own(mod, "Sciel", "Boss", "a")
    _shared(mod, "Other")
    _party(mod, {"name": "Boss", "everyone": "Boss"})
    _open(lua, mod)
    lua.execute('hovered = banner("Boss"); click("Delete")')


def test_deleting_a_party_build_warns_whose_builds_go_with_it(lua: LuaRuntime, mod: Path) -> None:
    _delete_party(lua, mod)
    assert lua.eval("popup_text()") == (
        'Delete party build\nDelete "Boss"? This also deletes each character\'s own build '
        'called "Boss": Sciel and Lune.\nDelete'
    )


def test_deleting_a_party_build_deletes_the_builds_of_exactly_its_name(
    lua: LuaRuntime, mod: Path
) -> None:
    _delete_party(lua, mod)
    lua.execute('click("Hold"); frames()')
    assert _written(mod) == ["Everyone/shared.json", "Lune/b.json"]


def test_cancelling_the_delete_of_a_party_build_keeps_everything(
    lua: LuaRuntime, mod: Path
) -> None:
    _delete_party(lua, mod)
    before = _written(mod)
    lua.execute('click("Cancel"); frames()')
    assert _written(mod) == before


def test_deleting_a_party_build_leaves_a_shared_build_of_its_name(
    lua: LuaRuntime, mod: Path
) -> None:
    _shared(mod, "Boss")
    _party(mod, {"name": "Boss", "everyone": "Boss"})
    _open(lua, mod)
    lua.execute('hovered = banner("Boss"); click("Delete"); click("Hold"); frames()')
    assert _written(mod) == ["Everyone/shared.json"]


@pytest.mark.parametrize(
    "ask",
    [
        'hovered = banner("Big fight"); binds.RIGHT_MOUSE_BUTTON()',
        'focused = nil; hovered = nil; click("Delete"); click("Big fight")',
    ],
    ids=["right click", "delete mode"],
)
def test_a_party_build_can_be_chosen_for_deletion(lua: LuaRuntime, mod: Path, ask: str) -> None:
    _swap(mod)
    _open(lua, mod)
    lua.execute(ask)
    assert 'Delete "Big fight"?' in str(lua.eval("popup_text()"))


@pytest.mark.parametrize("part", ["LuminaScrollBox", "LuminaPointCounter", "ScrollHint"])
def test_naming_a_party_build_shows_no_ones_luminas(
    empty: LuaRuntime, mod: Path, part: str
) -> None:
    _open(empty, mod)
    empty.execute('click("New Party Build")')
    assert empty.eval(f"open_window.{part}.visibility") == 1


def test_a_refusal_is_drawn_above_the_window_it_comes_from(empty: LuaRuntime, mod: Path) -> None:
    _open(empty, mod)
    empty.execute('click("New Party Build"); type_name("")')
    # Our windows are added at 1000.
    assert empty.eval("toast_depth > 1000")
