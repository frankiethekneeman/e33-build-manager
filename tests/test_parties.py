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
        ({"name": "x", "builds": {"Lune": "Gone"}}, "Lune has no build called “Gone”"),
        ({"name": "x", "builds": {"Sciel": "Boss"}}, "Sciel has no build called “Boss”"),
        ({"name": "x", "builds": {"Nobody": "Boss"}}, "You have no character called Nobody"),
        (
            {"name": "x", "builds": {"Lune": "Boss", "Maelle": "Boss"}},
            "You have no character called Maelle",
        ),
        ({"name": "x", "builds": {"Lune": "Boss"}}, "Picto “Dodge” is worn by Sciel"),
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
    logged = str(lua.eval('table.concat(lines, "\\n")'))
    assert "Picto “Fresh” is wanted by Lune and Sciel" in logged


def test_a_member_whose_build_is_missing_does_not_hold_their_pictos_from_others(
    lua: LuaRuntime, mod: Path
) -> None:
    _build(mod, "Lune", weapon="Lunerim", pictos=["Dodge"])
    _party(mod, {"name": "x", "builds": {"Lune": "Boss", "Sciel": "Gone"}})
    _open(lua, mod)
    logged = str(lua.eval('table.concat(lines, "\\n")'))
    assert "worn by Sciel" not in logged


def test_a_picto_one_member_lists_twice_is_not_also_wanted_by_two(
    lua: LuaRuntime, mod: Path
) -> None:
    _build(mod, "Lune", weapon="Lunerim", pictos=["Fresh", "Fresh"])
    _party(mod, {"name": "Solo", "builds": {"Lune": "Boss"}})
    _open(lua, mod)
    logged = str(lua.eval('table.concat(lines, "\\n")'))
    assert "wanted by" not in logged


def test_opening_the_party_builds_audits_what_everyone_has_on(lua: LuaRuntime, mod: Path) -> None:
    _swap(mod)
    lua.execute('sciel_worn.weapon = "Nothing"')
    _open(lua, mod)
    logged = str(lua.eval('table.concat(lines, "\\n")'))
    assert "this is a bug" in logged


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
    assert "more than one build called “Boss”" in str(lua.eval('table.concat(lines, "\\n")'))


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
    assert "bad.json\nLune has no build called “Gone”" in shown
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


# The Save button of the party build's window, among the others in its foot.
SAVE = "top_window().BackButton.parent.children[3]"


def _compose(lua: LuaRuntime, mod: Path) -> None:
    """Open the window that puts a party build together."""
    # The fake starts Lune with a Lumina and a skill no player could have equipped.
    lua.execute("learnt.OldLumina = true; costs.OldLumina = 1; unlocked[1].SkillType = 1")
    _open(lua, mod)
    lua.execute('click("New Party Build")')


def _new_party(lua: LuaRuntime, mod: Path, name: str | None = None) -> None:
    """Start a new party build, leave everyone as they are, type a name if given, and confirm."""
    _compose(lua, mod)
    lua.execute('click("Save")')
    if name is not None:
        lua.execute(f"type_name([[{name}]])")
    lua.execute('click("Confirm"); frames()')


def _pick(lua: LuaRuntime, character: str, choice: str, was: str = "Current") -> None:
    lua.execute(f'click("{character}: {was}"); click("{choice}")')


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
    _new_party(empty, mod, "Boss")
    assert str(empty.eval("popup_text()")).startswith("Party Builds\n1\n1\nBoss\n")


def test_a_new_party_build_is_offered_a_name_nobody_uses(empty: LuaRuntime, mod: Path) -> None:
    _own(mod, "Sciel", "Party 1", "a")
    _compose(empty, mod)
    empty.execute('click("Save")')
    assert empty.eval("typed()") == "Party 2"


@pytest.mark.parametrize(
    ("name", "reason"),
    [
        ("Mine", "Sciel already has a build called “Mine”"),
        ("Ours", "There is already a shared build called “Ours”"),
        ("Big fight", "There is already a party build called “Big fight”"),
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
    _compose(lua, mod)
    lua.execute(f'click("Save"); type_name("{name}")')
    assert (lua.eval("typed()"), lua.eval("toasts[#toasts]")) == ("Party 1", reason)


def test_no_build_is_saved_unless_all_of_them_can_be(empty: LuaRuntime, mod: Path) -> None:
    empty.execute("sciel_worn.weapon = nil")
    _compose(empty, mod)
    empty.execute('click("Save")')
    assert (empty.eval("toasts[#toasts]"), _written(mod)) == ("Sciel has no weapon to save", [])


def _delete_party(lua: LuaRuntime, mod: Path) -> None:
    """A party build "Boss" among builds of other names; ask to delete it."""
    _own(mod, "Lune", "Boss", "a")
    _own(mod, "Lune", "boss", "b")
    _own(mod, "Sciel", "Boss", "a")
    _shared(mod, "Other")
    _party(mod, {"name": "Boss", "everyone": "Boss"})
    _open(lua, mod)
    lua.execute('hovered = banner("Boss"); click("Edit"); click("Delete")')


def test_deleting_a_party_build_warns_whose_builds_go_with_it(lua: LuaRuntime, mod: Path) -> None:
    _delete_party(lua, mod)
    assert lua.eval("popup_text()") == (
        "Delete party build\nDelete “Boss”? This also deletes each character's own build "
        "called “Boss”: Sciel and Lune.\nDelete"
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
    lua.execute('hovered = banner("Boss"); click("Edit"); click("Delete"); click("Hold"); frames()')
    assert _written(mod) == ["Everyone/shared.json"]


@pytest.mark.parametrize(
    "ask",
    [
        'hovered = banner("Big fight"); binds.RIGHT_MOUSE_BUTTON()',
        'hovered = banner("Big fight"); click("Edit")',
        'focused = nil; hovered = nil; click("Edit"); click("Big fight")',
    ],
    ids=["right click", "the button on one", "edit mode"],
)
def test_a_party_build_can_be_chosen_for_editing(lua: LuaRuntime, mod: Path, ask: str) -> None:
    _swap(mod)
    _open(lua, mod)
    lua.execute(ask)
    assert str(lua.eval("popup_text()")).startswith("Edit Big fight\n")


def test_edit_mode_asks_which_party_build(lua: LuaRuntime, mod: Path) -> None:
    _swap(mod)
    _open(lua, mod)
    lua.execute('focused = nil; hovered = nil; click("Edit")')
    assert str(lua.eval("popup_text()")).startswith("Edit which party build?\n")


@pytest.mark.parametrize("part", ["LuminaScrollBox", "LuminaPointCounter", "ScrollHint"])
def test_naming_a_party_build_shows_no_ones_luminas(
    empty: LuaRuntime, mod: Path, part: str
) -> None:
    _compose(empty, mod)
    empty.execute('click("Save")')
    assert empty.eval(f"open_window.{part}.visibility") == 1


def test_a_refusal_is_drawn_above_the_window_it_comes_from(empty: LuaRuntime, mod: Path) -> None:
    _compose(empty, mod)
    empty.execute('click("Save"); type_name("")')
    # Our windows are added at 1000.
    assert empty.eval("toast_depth > 1000")


def test_a_new_party_build_starts_with_everyone_as_they_are(empty: LuaRuntime, mod: Path) -> None:
    _compose(empty, mod)
    shown = str(empty.eval("popup_text()"))
    assert shown.startswith("New Party Build\n2\n2\nSciel: Current")
    assert "Lune: Current" in shown


def test_a_characters_list_offers_current_left_out_and_their_builds(
    empty: LuaRuntime, mod: Path
) -> None:
    _own(mod, "Lune", "Mine", "a")
    _compose(empty, mod)
    empty.execute('click("Lune: Current")')
    shown = str(empty.eval("popup_text()")).split("\n")
    assert [line for line in shown if line in ("Current", "Not in this party build", "Mine")] == [
        "Current",
        "Not in this party build",
        "Mine",
    ]


def test_a_characters_list_offers_a_build_whose_picto_another_has_on(
    empty: LuaRuntime, mod: Path
) -> None:
    _build(mod, "Lune", weapon="Lunerim", pictos=["Dodge"])
    _compose(empty, mod)
    empty.execute('click("Lune: Current")')
    assert "Boss" in str(empty.eval("popup_text()"))


def test_a_characters_list_is_laid_over_the_party_build_and_set_off_from_it(
    empty: LuaRuntime, mod: Path
) -> None:
    _compose(empty, mod)
    empty.execute('click("Lune: Current")')
    assert empty.eval("window_count()") == 2
    assert empty.eval("top_window().translation.Y > 0")


def test_a_pick_returns_to_the_party_build_which_says_it(empty: LuaRuntime, mod: Path) -> None:
    _own(mod, "Lune", "Mine", "a")
    _compose(empty, mod)
    _pick(empty, "Lune", "Mine")
    assert empty.eval("window_count()") == 1
    assert "Lune: Mine" in str(empty.eval("popup_text()"))


def test_the_party_build_counts_who_is_in_it(empty: LuaRuntime, mod: Path) -> None:
    _compose(empty, mod)
    _pick(empty, "Lune", "Not in this party build")
    assert str(empty.eval("popup_text()")).startswith("New Party Build\n1\n2\n")


def test_a_saved_build_that_is_picked_is_named_and_not_copied(empty: LuaRuntime, mod: Path) -> None:
    _own(mod, "Lune", "Mine", "a")
    _compose(empty, mod)
    _pick(empty, "Lune", "Mine")
    empty.execute('click("Save"); type_name("Boss"); click("Confirm"); frames()')
    saved = json.loads((mod / "Builds/Party/boss.json").read_text())
    assert saved["builds"] == {"Lune": "Mine", "Sciel": "Boss"}
    assert _written(mod) == ["Lune/a.json", "Party/boss.json", "Sciel/boss.json"]


def test_a_character_left_out_has_no_part_in_the_party_build(empty: LuaRuntime, mod: Path) -> None:
    _compose(empty, mod)
    _pick(empty, "Sciel", "Not in this party build")
    empty.execute('click("Save"); type_name("Boss"); click("Confirm"); frames()')
    saved = json.loads((mod / "Builds/Party/boss.json").read_text())
    assert saved["builds"] == {"Lune": "Boss"}
    assert _written(mod) == ["Lune/boss.json", "Party/boss.json"]


def test_a_party_build_with_nobody_in_it_is_refused(empty: LuaRuntime, mod: Path) -> None:
    _compose(empty, mod)
    _pick(empty, "Sciel", "Not in this party build")
    _pick(empty, "Lune", "Not in this party build")
    empty.execute('click("Save")')
    assert empty.eval("toasts[#toasts]") == "A party build needs someone in it"


@pytest.mark.parametrize(
    ("sciel", "reason"),
    [
        ("Current", "Picto “Dodge” is wanted by Sciel and Lune"),
        ("Not in this party build", "Lune: Picto “Dodge” is worn by Sciel"),
    ],
    ids=["both want it", "worn by one left out"],
)
def test_characters_who_cannot_be_dressed_together_are_refused_saying_why(
    empty: LuaRuntime, mod: Path, sciel: str, reason: str
) -> None:
    _build(mod, "Lune", weapon="Lunerim", pictos=["Dodge"])
    _compose(empty, mod)
    _pick(empty, "Lune", "Boss")
    _pick(empty, "Sciel", sciel)
    empty.execute('click("Save")')
    assert empty.eval("toasts[#toasts]") == reason


@pytest.mark.parametrize("leave", ['click("Back")', "game_back()"], ids=["button", "the game"])
def test_backing_out_of_a_characters_list_returns_to_the_party_build(
    empty: LuaRuntime, mod: Path, leave: str
) -> None:
    _compose(empty, mod)
    empty.execute(f'click("Lune: Current"); {leave}; frames()')
    assert empty.eval("window_count()") == 1
    assert str(empty.eval("popup_text()")).startswith("New Party Build")


@pytest.mark.parametrize("leave", ['click("Back")', "game_back()"], ids=["button", "the game"])
def test_backing_out_of_the_party_build_returns_to_the_party_builds(
    empty: LuaRuntime, mod: Path, leave: str
) -> None:
    _compose(empty, mod)
    empty.execute(f"{leave}; frames()")
    assert empty.eval("window_count()") == 1
    assert str(empty.eval("popup_text()")).startswith("Party Builds")


def test_naming_replaces_the_party_build_window(empty: LuaRuntime, mod: Path) -> None:
    _compose(empty, mod)
    empty.execute('click("Save")')
    assert empty.eval("window_count()") == 1


@pytest.mark.parametrize("leave", ['click("Cancel")', "game_back()"], ids=["button", "the game"])
def test_backing_out_of_the_name_returns_to_the_party_build_as_it_was(
    empty: LuaRuntime, mod: Path, leave: str
) -> None:
    _compose(empty, mod)
    _pick(empty, "Lune", "Not in this party build")
    empty.execute(f'click("Save"); {leave}; frames()')
    shown = str(empty.eval("popup_text()"))
    assert "Lune: Not in this party build" in shown


def test_leaving_the_party_screen_closes_a_stack_of_windows(empty: LuaRuntime, mod: Path) -> None:
    _compose(empty, mod)
    empty.execute('click("Lune: Current"); leave_party()')
    assert empty.eval("window_count()") == 0


def test_a_window_with_another_over_it_does_nothing(empty: LuaRuntime, mod: Path) -> None:
    _compose(empty, mod)
    empty.execute('click("Lune: Current"); click("Save")')
    assert empty.eval("window_count()") == 2


@pytest.mark.parametrize(
    "steps",
    ['click("Lune: Current"); click("Current")', 'click("Save"); click("Cancel")'],
    ids=["a pick", "the name"],
)
def test_with_keys_focus_is_on_a_character_again_after_a_step_beyond(
    empty: LuaRuntime, mod: Path, steps: str
) -> None:
    empty.execute("navigating = true")
    _compose(empty, mod)
    empty.execute(f"{steps}; frames()")
    assert empty.eval('focused == banner("Lune: Current") or focused == banner("Sciel: Current")')


def test_the_party_builds_window_saves_from_its_foot(empty: LuaRuntime, mod: Path) -> None:
    _compose(empty, mod)
    assert "Save" in str(empty.eval("popup_text()")).split("\n")
    assert empty.eval("top_window().SelectActionBinding.visibility") == 1


def test_save_is_pressed_by_an_action_that_leaves_a_to_pick_rows(
    empty: LuaRuntime, mod: Path
) -> None:
    _compose(empty, mod)
    assert empty.eval(f"{SAVE}.action") == "CommonUI_GameMenu_ToggleFavorite"


@pytest.mark.parametrize(
    "button",
    ["top_window().BackButton", SAVE],
    ids=["Back", "Save"],
)
def test_the_buttons_at_the_foot_of_a_party_builds_window_take_no_focus(
    empty: LuaRuntime, mod: Path, button: str
) -> None:
    _compose(empty, mod)
    assert empty.eval(f"{button}.focusable") is False


@pytest.mark.parametrize("button", ["ConfirmButton", "CancelButton"])
def test_the_buttons_of_the_name_window_take_no_focus(
    empty: LuaRuntime, mod: Path, button: str
) -> None:
    _compose(empty, mod)
    empty.execute('click("Save")')
    assert empty.eval(f"open_window.{button}.focusable") is False


@pytest.mark.parametrize(
    "button",
    ["top_window().BackButton", SAVE],
    ids=["Back", "Save"],
)
def test_the_buttons_at_the_foot_of_a_party_builds_window_have_no_banner(
    empty: LuaRuntime, mod: Path, button: str
) -> None:
    _compose(empty, mod)
    assert empty.eval(f"{button}.Background.visibility") == 1


@pytest.mark.parametrize("button", ["ConfirmButton", "CancelButton"])
def test_the_buttons_of_the_name_window_have_no_banner(
    empty: LuaRuntime, mod: Path, button: str
) -> None:
    _compose(empty, mod)
    empty.execute('click("Save")')
    assert empty.eval(f"open_window.{button}.Background.visibility") == 1


def test_the_edit_button_has_no_banner(lua: LuaRuntime, mod: Path) -> None:
    _swap(mod)
    _open(lua, mod)
    assert lua.eval("top_window().BackButton.parent.children[3].Background.visibility") == 1


def test_focus_holds_on_the_last_character_going_down(empty: LuaRuntime, mod: Path) -> None:
    _compose(empty, mod)
    last = 'banner("Lune: Current")'
    assert empty.eval(f"{last}.rules[3] == {last}")


def _edit(lua: LuaRuntime, mod: Path, content: object = None) -> None:
    """Open a party build for editing: by default "Big fight", which Lune is left out of."""
    _own(mod, "Lune", "Mine", "a")
    _own(mod, "Sciel", "Boss", "a")
    _party(mod, content or {"name": "Big fight", "builds": {"Sciel": "Boss"}})
    _open(lua, mod)
    lua.execute('hovered = banner("Big fight"); click("Edit")')


def _saved_party(mod: Path) -> object:
    return json.loads((mod / "Builds/Party/boss.json").read_text())["builds"]


def test_editing_starts_each_character_on_what_the_party_build_has(
    empty: LuaRuntime, mod: Path
) -> None:
    _edit(empty, mod)
    shown = str(empty.eval("popup_text()"))
    assert "Sciel: Boss" in shown
    assert "Lune: Not in this party build" in shown


def test_editing_offers_no_new_build_of_what_is_on(empty: LuaRuntime, mod: Path) -> None:
    _edit(empty, mod)
    empty.execute('click("Lune: Not in this party build")')
    assert "Current" not in str(empty.eval("popup_text()")).split("\n")


def test_saving_an_edit_changes_the_party_build_without_asking_a_name(
    empty: LuaRuntime, mod: Path
) -> None:
    _edit(empty, mod)
    _pick(empty, "Lune", "Mine", was="Not in this party build")
    empty.execute('click("Save"); frames()')
    assert _saved_party(mod) == {"Lune": "Mine", "Sciel": "Boss"}
    assert str(empty.eval("popup_text()")).startswith("Party Builds\n")


def test_saving_an_edit_makes_no_builds(empty: LuaRuntime, mod: Path) -> None:
    _edit(empty, mod)
    before = _written(mod)
    _pick(empty, "Lune", "Mine", was="Not in this party build")
    empty.execute('click("Save"); frames()')
    assert _written(mod) == before


def test_saving_an_edit_that_changes_nothing_leaves_the_file_as_it_is(
    empty: LuaRuntime, mod: Path
) -> None:
    _own(mod, "Lune", "Boss", "b")
    _edit(empty, mod, {"name": "Big fight", "everyone": "Boss", "note": "mine"})
    empty.execute('click("Save"); frames()')
    assert "everyone" in (mod / "Builds/Party/boss.json").read_text()


def test_an_edit_that_leaves_nobody_is_refused(empty: LuaRuntime, mod: Path) -> None:
    _edit(empty, mod)
    _pick(empty, "Sciel", "Not in this party build", was="Boss")
    empty.execute('click("Save")')
    assert empty.eval("toasts[#toasts]") == "A party build needs someone in it"
    assert _saved_party(mod) == {"Sciel": "Boss"}


@pytest.mark.parametrize("cancel", ['click("Cancel")', "binds.ESCAPE()"], ids=["button", "escape"])
def test_cancelling_a_delete_returns_to_the_edit_with_its_changes(
    empty: LuaRuntime, mod: Path, cancel: str
) -> None:
    _edit(empty, mod)
    _pick(empty, "Lune", "Mine", was="Not in this party build")
    empty.execute(f'click("Delete"); {cancel}; frames()')
    shown = str(empty.eval("popup_text()"))
    assert shown.startswith("Edit Big fight\n")
    assert "Lune: Mine" in shown


@pytest.mark.parametrize(
    ("steps", "action"),
    [("", "CommonUI_Navigation_Modal_Update"), ('click("Edit"); click("Big fight")', None)],
    ids=["the list", "the edit page"],
)
def test_edit_and_delete_are_pressed_by_different_actions(
    lua: LuaRuntime, mod: Path, steps: str, action: str | None
) -> None:
    _swap(mod)
    _open(lua, mod)
    if steps:
        lua.execute(f"focused = nil; hovered = nil; {steps}")
    assert lua.eval("prompt_key") == (action or "CommonUI_Navigation_Modal_Delete")


@pytest.mark.parametrize(
    "sciel", ["Mine", "Not in this party build"], ids=["a saved pick", "one left out"]
)
def test_a_party_build_may_have_the_name_of_a_build_it_will_not_make(
    empty: LuaRuntime, mod: Path, sciel: str
) -> None:
    _own(mod, "Sciel", "Mine", "a")
    _compose(empty, mod)
    _pick(empty, "Sciel", sciel)
    empty.execute('click("Save"); type_name("Mine"); click("Confirm"); frames()')
    assert "Party/mine.json" in _written(mod)


def test_deleting_a_party_build_leaves_a_build_of_its_name_that_it_does_not_use(
    lua: LuaRuntime, mod: Path
) -> None:
    _own(mod, "Lune", "Boss", "a")
    _own(mod, "Sciel", "Boss", "a")
    _party(mod, {"name": "Boss", "builds": {"Lune": "Boss"}})
    _open(lua, mod)
    lua.execute('hovered = banner("Boss"); click("Edit"); click("Delete"); click("Hold"); frames()')
    assert _written(mod) == ["Sciel/a.json"]


def _failed(lua: LuaRuntime, mod: Path, content: object = None) -> None:
    """Open the party Failed Loads: by default a party build wanting a build Lune lacks."""
    _own(mod, "Lune", "Mine", "a")
    _own(mod, "Sciel", "Boss", "a")
    _party(mod, content or {"name": "Big fight", "builds": {"Lune": "Gone", "Sciel": "Boss"}})
    _open(lua, mod)
    lua.execute('click("Failed Loads (1)"); frames()')


def _edit_failed(lua: LuaRuntime, mod: Path) -> None:
    _failed(lua, mod)
    lua.execute('hovered = banner("boss.json"); click("Edit")')


def _title(lua: LuaRuntime) -> str:
    return str(lua.eval("popup_text()")).split("\n", maxsplit=1)[0]


def test_editing_a_failed_party_build_shows_what_its_file_asks_for(
    empty: LuaRuntime, mod: Path
) -> None:
    _edit_failed(empty, mod)
    shown = str(empty.eval("popup_text()"))
    assert shown.startswith("Edit Big fight\n")
    assert "Lune: Gone" in shown
    assert "Sciel: Boss" in shown


def test_a_right_click_on_a_failed_party_build_edits_it(empty: LuaRuntime, mod: Path) -> None:
    _failed(empty, mod)
    empty.execute('hovered = banner("boss.json"); binds.RIGHT_MOUSE_BUTTON()')
    assert _title(empty) == "Edit Big fight"


def test_edit_with_no_failed_party_build_highlighted_asks_which(
    empty: LuaRuntime, mod: Path
) -> None:
    _failed(empty, mod)
    empty.execute('focused = nil; hovered = nil; click("Edit")')
    assert _title(empty) == "Edit which party build?"


def test_the_failed_party_build_picked_after_edit_is_the_one_edited(
    empty: LuaRuntime, mod: Path
) -> None:
    _failed(empty, mod)
    empty.execute('focused = nil; hovered = nil; click("Edit"); click("boss.json")')
    assert _title(empty) == "Edit Big fight"


def test_pressing_a_failed_party_build_does_nothing(empty: LuaRuntime, mod: Path) -> None:
    _failed(empty, mod)
    empty.execute('click("boss.json"); frames()')
    assert _title(empty) == "Party Failed Loads"


def test_a_party_file_that_cannot_be_read_is_not_offered_for_editing(
    empty: LuaRuntime, mod: Path
) -> None:
    _failed(empty, mod, "junk")
    assert "Edit" not in str(empty.eval("popup_text()")).split("\n")


def _failed_beside_junk(lua: LuaRuntime, mod: Path, junk: str = "junk.json") -> None:
    """Open the party Failed Loads on one file that can be edited and one too broken to be."""
    _own(mod, "Lune", "Mine", "a")
    _own(mod, "Sciel", "Boss", "a")
    _party(mod, {"name": "Big fight", "builds": {"Lune": "Gone", "Sciel": "Boss"}})
    (mod / "Builds/Party" / junk).write_text("junk")
    _open(lua, mod)
    lua.execute('click("Failed Loads (2)"); frames()')


_ON_JUNK = ['move_to(banner("junk.json"))', 'point_at(banner("junk.json"))']


@pytest.mark.parametrize("arrive", _ON_JUNK, ids=["focus", "mouse"])
def test_the_edit_prompt_goes_while_the_player_is_on_a_file_too_broken_to_edit(
    empty: LuaRuntime, mod: Path, arrive: str
) -> None:
    _failed_beside_junk(empty, mod)
    empty.execute(arrive)
    assert not empty.eval('on_show("Edit")')


@pytest.mark.parametrize(
    "visit",
    [
        'move_to(banner("junk.json")); move_to(banner("boss.json"))',
        'point_at(banner("junk.json")); point_away(banner("junk.json"))',
    ],
    ids=["focus", "mouse"],
)
def test_the_edit_prompt_returns_once_the_player_leaves_a_broken_file(
    empty: LuaRuntime, mod: Path, visit: str
) -> None:
    _failed_beside_junk(empty, mod)
    empty.execute(visit)
    assert empty.eval('on_show("Edit")')


def test_there_is_no_edit_prompt_when_focus_opens_on_a_broken_file(
    empty: LuaRuntime, mod: Path
) -> None:
    _failed_beside_junk(empty, mod, junk="a-junk.json")
    assert not empty.eval('on_show("Edit")')


@pytest.mark.parametrize("arrive", _ON_JUNK, ids=["focus", "mouse"])
def test_the_edit_key_does_nothing_on_a_file_too_broken_to_edit(
    empty: LuaRuntime, mod: Path, arrive: str
) -> None:
    _failed_beside_junk(empty, mod)
    empty.execute(f'{arrive}; click("Edit"); frames()')
    assert _title(empty) == "Party Failed Loads"


def test_pressing_a_file_that_leads_nowhere_does_not_mark_it(empty: LuaRuntime, mod: Path) -> None:
    _failed_beside_junk(empty, mod)
    empty.execute('click("junk.json")')
    assert not empty.eval('banner("junk.json").selected')


def test_fixing_a_failed_party_build_lists_it(empty: LuaRuntime, mod: Path) -> None:
    _edit_failed(empty, mod)
    _pick(empty, "Lune", "Mine", was="Gone")
    empty.execute('click("Save"); frames()')
    assert str(empty.eval("popup_text()")).startswith("Party Builds\n1\n1\nBig fight\n")


def test_saving_a_failed_party_build_as_it_is_says_why_not(empty: LuaRuntime, mod: Path) -> None:
    _edit_failed(empty, mod)
    empty.execute('click("Save")')
    assert empty.eval("toasts[#toasts]") == "Lune has no build called “Gone”"


@pytest.mark.parametrize(
    "leave", ['click("Back")', "game_back()"], ids=["its button", "the game's Back"]
)
def test_leaving_the_edit_of_a_failed_party_build_returns_to_failed_loads(
    empty: LuaRuntime, mod: Path, leave: str
) -> None:
    _edit_failed(empty, mod)
    empty.execute(f"{leave}; frames()")
    assert _title(empty) == "Party Failed Loads"


def test_a_cancelled_delete_keeps_the_way_back_to_failed_loads(
    empty: LuaRuntime, mod: Path
) -> None:
    _edit_failed(empty, mod)
    empty.execute('click("Delete"); click("Cancel"); frames(); click("Back"); frames()')
    assert _title(empty) == "Party Failed Loads"


def test_a_failed_party_build_can_be_deleted(empty: LuaRuntime, mod: Path) -> None:
    _edit_failed(empty, mod)
    empty.execute('click("Delete"); click("Hold"); frames()')
    assert _written(mod) == ["Lune/a.json", "Sciel/a.json"]


def test_failed_loads_shows_the_key_that_edits(empty: LuaRuntime, mod: Path) -> None:
    _failed(empty, mod)
    empty.execute("navigating = true; binds.DOWN_ARROW(); frames()")
    assert empty.eval("shows(delete_prompt)") == "E"


@pytest.mark.parametrize(
    ("named", "builds", "problem"),
    [
        (
            ("Fresh", "New Leaf"),
            {"Lune": "Boss", "Sciel": "Boss"},
            "Picto “New Leaf” (Fresh) is wanted by Lune and Sciel",
        ),
        (
            ("Lune", "Lune the Wise"),
            {"Lune": "Gone"},
            "Lune the Wise (Lune) has no build called “Gone”",
        ),
    ],
    ids=["a Picto two want", "a character missing a build"],
)
def test_a_party_problem_gives_the_name_on_screen_then_the_one_a_file_uses(
    lua: LuaRuntime, mod: Path, named: tuple[str, str], builds: object, problem: str
) -> None:
    _build(mod, "Lune", weapon="Lunerim", pictos=["Fresh"])
    _build(mod, "Sciel", weapon="Scythe", pictos=["Fresh"])
    _party(mod, {"name": "x", "builds": builds})
    thing, shown = named
    lua.execute(f'display_names["{thing}"] = "{shown}"')
    _open(lua, mod)
    assert problem in str(lua.eval('table.concat(lines, "\\n")'))


def _count_reads_of_what_is_on(lua: LuaRuntime) -> None:
    """Count the characters whose loadout is read from here on."""
    lua.execute("""
        reads = 0
        local game = require("game")
        local read = game.read_loadout
        game.read_loadout = function(data)
            reads = reads + 1
            return read(data)
        end
    """)


def test_listing_party_builds_reads_what_each_character_has_on_once(
    lua: LuaRuntime, mod: Path
) -> None:
    _swap(mod)
    again = {"name": "Rematch", "builds": {"Lune": "Boss", "Sciel": "Boss"}}
    (mod / "Builds/Party/again.json").write_text(json.dumps(again))
    _start(lua, mod)
    _count_reads_of_what_is_on(lua)
    lua.execute('require("parties").list()')
    assert lua.eval("reads") == 2


def test_listing_a_characters_builds_reads_what_each_has_on_once(
    lua: LuaRuntime, mod: Path
) -> None:
    _build(mod, "Lune", weapon="Lunerim", pictos=["Dodge"], stem="a")
    _build(mod, "Lune", weapon="Lunerim", pictos=[], stem="b")
    _start(lua, mod)
    _count_reads_of_what_is_on(lua)
    lua.execute('require("builds").list("Lune")')
    assert lua.eval("reads") == 2


def _two_parties_sharing_a_lumina(lua: LuaRuntime, mod: Path) -> None:
    _swap(mod)
    loadout = {"pictos": [], "luminas": ["OldLumina"], "skills": []}
    build = {"name": "Boss", "character": "Lune", "loadout": loadout}
    (mod / "Builds/Lune/a.json").write_text(json.dumps(build))
    again = {"name": "Rematch", "builds": {"Lune": "Boss", "Sciel": "Boss"}}
    (mod / "Builds/Party/again.json").write_text(json.dumps(again))
    _start(lua, mod)


@pytest.mark.parametrize("read", ["collect_mastered", "lumina_cost"])
def test_listing_party_builds_reads_what_they_share_from_the_game_once(
    lua: LuaRuntime, mod: Path, read: str
) -> None:
    _two_parties_sharing_a_lumina(lua, mod)
    lua.execute(f"""
        reads = 0
        local game = require("game")
        local real = game.{read}
        game.{read} = function(...)
            reads = reads + 1
            return real(...)
        end
        require("parties").list()
    """)
    assert lua.eval("reads") == 1
