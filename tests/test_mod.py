import json
import shutil
from pathlib import Path

import pytest
from lupa.lua54 import LuaError, LuaRuntime

_ROOT = Path(__file__).resolve().parents[1]


def _loadout(**changes: object) -> str:
    """Write a loadout as a Lua table: a bare one, with any part replaced."""
    parts: dict[str, object] = {
        "weapon": "Lunerim",
        "pictos": [],
        "luminas": ["Dodger"],
        "skills": ["Immolation", "IceGust"],
    } | changes

    def show(value: object) -> str:
        if isinstance(value, list):
            return "{" + ", ".join(map(show, value)) + "}"
        return json.dumps(value)

    return "{" + ", ".join(f"{key} = {show(value)}" for key, value in parts.items()) + "}"


@pytest.fixture
def scripts(tmp_path: Path) -> Path:
    return Path(shutil.copytree(_ROOT / "mod/BuildManager", tmp_path / "BuildManager")) / "Scripts"


@pytest.fixture
def lua(scripts: Path) -> LuaRuntime:
    runtime = LuaRuntime(unpack_returned_tuples=True)
    runtime.execute(f"package.path = [[{scripts}/?.lua;]] .. package.path")
    runtime.execute((_ROOT / "tests/fake_ue4ss.lua").read_text())

    def scan(folder: str) -> object:
        return runtime.table_from(sorted(str(path) for path in Path(folder).iterdir()))

    def make_directory(path: str) -> None:
        Path(path).mkdir(parents=True, exist_ok=True)

    runtime.globals()["scan"] = scan
    runtime.globals()["make_directory"] = make_directory
    runtime.execute(f"apply = dofile([[{scripts / 'apply.lua'}]])")
    runtime.execute(f"validate = dofile([[{scripts / 'validate.lua'}]])")
    return runtime


def _apply(lua: LuaRuntime, loadout: str) -> None:
    lua.execute(f'apply("Lune", {loadout})')


def _change(loadout: str, character: str = "Lune") -> str:
    """Write the Lua asking what stops the character being put in the loadout."""
    changes = f'{{ {{ character = "{character}", loadout = {loadout} }} }}'
    return f'require("equipped").problems(require("equipped").read(), {changes})'


def _validate(lua: LuaRuntime, loadout: str, character: str = "Lune") -> str:
    found = _change(loadout, character)
    return str(lua.eval(f'table.concat(require("problems").describe_all({found}), "; ")'))


def _problems(lua: LuaRuntime, found: str) -> list[dict[str, object]]:
    return list(json.loads(str(lua.eval(f'require("vendor.json").encode({found})'))))


def _read(lua: LuaRuntime, part: str) -> str:
    return str(lua.eval(f"describe().{part}"))


@pytest.mark.parametrize(
    ("part", "expected"),
    [
        ("weapon", "Lunerim"),
        ("pictos", ""),
        ("passives", "Dodger"),
        ("skills", "Immolation,IceGust"),
    ],
)
def test_apply_leaves_only_the_loadout(lua: LuaRuntime, part: str, expected: str) -> None:
    _apply(lua, _loadout())
    assert _read(lua, part) == expected


def test_apply_keeps_what_the_new_gear_grants(lua: LuaRuntime) -> None:
    _apply(lua, _loadout(weapon="Potierim", pictos=["AutoShell"], luminas=[]))
    assert _read(lua, "passives") == "AutoShell,PotierimPassive"


def test_apply_changes_nothing_when_a_part_is_missing(lua: LuaRuntime) -> None:
    with pytest.raises(LuaError, match="not owned"):
        _apply(lua, _loadout(weapon="Nothing"))
    assert _read(lua, "passives") == "AutoShell,OldLumina,PotierimPassive"


def test_apply_restores_the_old_weapon_when_the_game_refuses_the_new(lua: LuaRuntime) -> None:
    lua.execute('refused = "Lunerim"')
    with pytest.raises(LuaError, match="refused"):
        _apply(lua, _loadout())
    assert _read(lua, "weapon") == "Potierim"


def test_validate_accepts_a_loadout_the_character_can_wear(lua: LuaRuntime) -> None:
    assert not _validate(lua, _loadout())


@pytest.mark.parametrize(
    ("loadout", "problem"),
    [
        (_loadout(weapon="Nothing"), "Weapon “Nothing” is not owned"),
        (_loadout(weapon="OthersSword"), "“OthersSword” is not a weapon this character can use"),
        (_loadout(weapon="Dodge"), "“Dodge” is not a weapon this character can use"),
        (_loadout(pictos=["Nothing"]), "Picto “Nothing” is not owned"),
        (_loadout(pictos=["Lunerim"]), "“Lunerim” is not a Picto"),
        (_loadout(skills=["Mayhem"]), "Skill “Mayhem” is not learned"),
        (_loadout(skills=["Tremor"]), "“Tremor” is a Gradient Attack"),
        (_loadout(skills=["IceGust", "IceGust"]), "“IceGust” is listed twice in skills"),
        (_loadout(skills=list("abcdefg")), "7 skills and room for 6"),
        (_loadout(luminas=["Fresh"]), "Picto “Fresh” is not mastered"),
        (_loadout(pictos=["AutoShell"], luminas=["AutoShell"]), "both a Picto and a Lumina"),
        (_loadout(luminas=["AutoShell", "Big"]), "cost 19 and there are 10"),
    ],
)
def test_validate_reports_why_a_loadout_cannot_be_applied(
    lua: LuaRuntime, loadout: str, problem: str
) -> None:
    assert problem in _validate(lua, loadout)


def test_validate_reports_a_picto_worn_by_someone_else(lua: LuaRuntime) -> None:
    lua.execute('sciel_worn.pictos[0] = "Dodge"')
    assert "Picto “Dodge” is worn by Sciel" in _validate(lua, _loadout(pictos=["Dodge"]))


def test_validate_checks_those_not_changing_too_and_says_whose(lua: LuaRuntime) -> None:
    lua.execute('sciel_worn.weapon = "Nothing"')
    assert _validate(lua, _loadout()) == "Sciel: Weapon “Nothing” is not owned"


def test_validate_judges_a_change_and_not_what_it_replaces(lua: LuaRuntime) -> None:
    lua.execute('weapon = "Nothing"')
    assert not _validate(lua, _loadout())


def test_validate_reports_every_problem_at_once(lua: LuaRuntime) -> None:
    problems = _validate(lua, _loadout(weapon="Nothing", skills=["Mayhem"]))
    assert len(problems.split("; ")) == 2


def test_validate_reports_an_unknown_character(lua: LuaRuntime) -> None:
    assert _validate(lua, _loadout(), "Nobody") == "Nobody was not found"


def test_validate_fails_closed_when_a_check_cannot_run(lua: LuaRuntime) -> None:
    lua.execute("StaticFindObject = nil")
    assert "Could not check" in _validate(lua, _loadout())


def _fill(lua: LuaRuntime, scripts: Path, **files: str | None) -> None:
    """Replace Lune's build folder: each file names a weapon, or is junk if None."""
    folder = scripts.parent / "Builds/Lune"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir()
    for stem, weapon in files.items():
        loadout: dict[str, object] = {"weapon": weapon, "pictos": [], "luminas": [], "skills": []}
        build = {"name": stem, "character": "Lune", "loadout": loadout}
        (folder / f"{stem}.json").write_text("junk" if weapon is None else json.dumps(build))
    lua.execute(f'list_folder("Lune", [[{folder}]]); dofile([[{scripts / "main.lua"}]]); start()')


def _popup(lua: LuaRuntime) -> str:
    return str(lua.eval("popup_text()"))


def _open(lua: LuaRuntime, scripts: Path, **files: str | None) -> None:
    """Fill the folder and open the list."""
    _fill(lua, scripts, **files)
    lua.execute("open_builds()")


def test_the_overview_gets_one_builds_button(lua: LuaRuntime, scripts: Path) -> None:
    _fill(lua, scripts)
    lua.execute("show_overview(); show_overview()")
    assert lua.eval("#grid.children") == 2


def test_arriving_in_the_world_again_does_not_hook_twice(lua: LuaRuntime, scripts: Path) -> None:
    _fill(lua, scripts)
    before = lua.eval("registrations")
    lua.execute("start()")
    assert lua.eval("registrations") == before


def test_the_builds_button_opens_the_list(lua: LuaRuntime, scripts: Path) -> None:
    _fill(lua, scripts, a="Lunerim")
    lua.execute('show_overview(); click("Builds")')
    assert "Lune Builds" in _popup(lua)


@pytest.mark.parametrize("line", ["Lune Builds", "a", "b", "2\n3"])
def test_the_list_holds_the_shown_characters_builds(
    lua: LuaRuntime, scripts: Path, line: str
) -> None:
    _open(lua, scripts, b="Potierim", a="Lunerim", c="Nothing")
    assert line in _popup(lua)


@pytest.mark.parametrize("bad", ["Nothing", None], ids=["invalid", "unreadable"])
def test_a_bad_build_is_not_offered(lua: LuaRuntime, scripts: Path, bad: str | None) -> None:
    _open(lua, scripts, a=bad)
    with pytest.raises(LuaError, match="no button says a"):
        lua.execute('click("a")')
    assert "New Build" in _popup(lua)


def test_a_character_without_a_folder_has_no_builds(lua: LuaRuntime, scripts: Path) -> None:
    lua.execute('shown.HardcodedNameID = FName("Sciel")')
    _open(lua, scripts)
    assert "Sciel Builds\n0\n0\nNew Build" in _popup(lua)


def test_picking_a_build_applies_it_and_closes_the_list(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, a="Lunerim", b="Potierim")
    lua.execute('click("a")')
    assert _read(lua, "weapon") == "Lunerim"
    assert not _popup(lua)
    assert lua.eval("redraws") == 1


@pytest.mark.parametrize(
    "leave",
    [
        'click("Back")',
        'click("Builds")',
        'fire("Modal_C:BP_OnDeactivated", open_window)',
        'fire("Container_C:BP_OnDeactivated", {})',
        'shown.HardcodedNameID = FName("Sciel"); show_overview()',
    ],
    ids=["back", "button", "game closed it", "menu closed", "other character"],
)
def test_the_list_closes_without_changing_anything(
    lua: LuaRuntime, scripts: Path, leave: str
) -> None:
    _open(lua, scripts, a="Lunerim")
    lua.execute("show_overview()")
    lua.execute(leave)
    assert not _popup(lua)
    assert _read(lua, "weapon") == "Potierim"


def test_a_pick_applies_nothing_once_the_page_shows_someone_else(
    lua: LuaRuntime, scripts: Path
) -> None:
    _open(lua, scripts, a="Lunerim")
    lua.execute('shown.HardcodedNameID = FName("Sciel"); click("a")')
    assert _read(lua, "weapon") == "Potierim"


@pytest.mark.parametrize(
    "away", ["menu_open = false", 'overview.GetClass = fake_widget("Other").GetClass']
)
def test_the_button_does_nothing_off_the_overview(
    lua: LuaRuntime, scripts: Path, away: str
) -> None:
    _fill(lua, scripts, a="Lunerim")
    lua.execute(f'show_overview(); {away}; click("Builds")')
    assert not _popup(lua)


def test_other_buttons_are_left_alone(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, a="Lunerim")
    lua.execute(
        'hooks["/Script/UMG.Widget:ForceLayoutPrepass"]'
        '({ get = function() return fake_widget("Other") end })'
    )
    assert "Lune Builds" in _popup(lua)


def test_the_first_build_has_focus_for_a_controller(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, a="Lunerim", b="Potierim")
    lua.execute("focused = nil; frames()")
    assert lua.eval("focused.class") == "WBP_BaseButton_C"


@pytest.mark.parametrize("leave", ['click("Builds")', 'click("a")'], ids=["closed", "picked"])
def test_closing_the_list_hands_focus_back(lua: LuaRuntime, scripts: Path, leave: str) -> None:
    _open(lua, scripts, a="Lunerim")
    lua.execute(leave)
    assert lua.eval("open_window.active") is False


def test_each_build_shows_its_lumina_cost(lua: LuaRuntime, scripts: Path) -> None:
    folder = scripts.parent / "Builds/Lune"
    _fill(lua, scripts)
    loadout = {"weapon": "Lunerim", "pictos": [], "luminas": ["Dodger"], "skills": []}
    build = folder / "a.json"
    build.write_text(json.dumps({"name": "a", "character": "Lune", "loadout": loadout}))
    lua.execute("open_builds()")
    assert "a\n1" in _popup(lua)


def test_no_banner_opens_the_games_create_set(lua: LuaRuntime, scripts: Path) -> None:
    _fill(lua, scripts, a="Lunerim")
    lua.execute('show_overview(); click("Builds"); click("a")')
    assert lua.eval("create_sets_opened") == 0


def test_a_banner_that_cannot_be_unhooked_is_not_shown(lua: LuaRuntime, scripts: Path) -> None:
    _fill(lua, scripts, a="Lunerim")
    lua.execute("clear_works = false; show_overview()")
    assert lua.eval("#grid.children") == 1
    assert not _popup(lua)


_LEFT, _RIGHT, _UP, _DOWN = 0, 1, 2, 3


@pytest.mark.parametrize(
    ("moves", "expected"),
    [
        ([_RIGHT], "b"),
        ([_DOWN], "c"),
        ([_RIGHT, _LEFT], "a"),
        ([_DOWN, _UP], "a"),
        ([_LEFT, _UP], "a"),
        ([_RIGHT, _RIGHT], "b"),
        ([_RIGHT, _DOWN], "New Build"),
        ([_DOWN, _DOWN], "c"),
        ([_RIGHT, _DOWN, _DOWN], "New Build"),
        ([_DOWN, _DOWN, _UP], "a"),
    ],
)
def test_the_directions_move_between_banners(
    lua: LuaRuntime, scripts: Path, moves: list[int], expected: str
) -> None:
    _open(lua, scripts, a="Lunerim", b="Lunerim", c="Lunerim")
    steps = "; ".join(f"focused = focused.rules[{move}]" for move in moves)
    lua.execute(steps)
    # The four banners' buttons are made first.
    number = ["a", "b", "c", "New Build"].index(expected) + 1
    assert lua.eval(f"focused == buttons[{number}]")


@pytest.mark.parametrize("moves", [[], [_DOWN]], ids=["on the first", "after moving"])
def test_focus_lost_to_an_input_change_is_given_back(
    lua: LuaRuntime, scripts: Path, moves: list[int]
) -> None:
    _open(lua, scripts, a="Lunerim", b="Lunerim")
    lua.execute("frames()")
    for move in moves:
        lua.execute(f"focused = focused.rules[{move}]")
    # The game announces the change, and only afterwards moves focus away.
    lua.execute(
        "had = focused\n"
        "for path, callback in pairs(hooks) do\n"
        '    if path:match("OnInputMethodChanged$") then callback() end\n'
        "end\n"
        "focused = nil; frames()"
    )
    assert lua.eval("focused == had")


def test_opened_with_the_mouse_nothing_is_lit_until_an_arrow(
    lua: LuaRuntime, scripts: Path
) -> None:
    lua.execute("navigating = false")
    _open(lua, scripts, a="Lunerim", b="Lunerim")
    lua.execute("frames()")
    assert lua.eval("focused") is None
    lua.execute("binds.DOWN_ARROW(); frames()")
    assert lua.eval("focused.class") == "WBP_BaseButton_C"


@pytest.mark.parametrize(
    ("navigating", "then"), [("true", "follows"), ("false", "stays")], ids=["keys", "mouse"]
)
def test_a_list_opens_following_focus_unless_the_mouse_is_in_use(
    lua: LuaRuntime, scripts: Path, navigating: str, then: str
) -> None:
    lua.execute(f"navigating = {navigating}")
    _open(lua, scripts, a="Lunerim", b="Lunerim")
    assert lua.eval("on_focus_move()") == then


@pytest.mark.parametrize(
    ("start", "switch", "then"),
    [
        ("false", "binds.DOWN_ARROW()", "follows"),
        ("true", "point_at(buttons[1])", "stays"),
        ("false", 'input_type = 1; fire("Modal_C:OnInputMethodChanged", {})', "follows"),
        ("true", 'navigating = false; fire("Modal_C:OnInputMethodChanged", {})', "stays"),
    ],
    ids=["to an arrow", "to the pointer", "to a controller", "to the mouse"],
)
def test_a_list_changes_whether_it_follows_focus_with_the_player(
    lua: LuaRuntime, scripts: Path, start: str, switch: str, then: str
) -> None:
    lua.execute(f"navigating = {start}")
    _open(lua, scripts, a="Lunerim", b="Lunerim")
    lua.execute(f"frames(); {switch}; frames()")
    assert lua.eval("on_focus_move()") == then


@pytest.mark.parametrize("input_type", [0, 1], ids=["keys", "controller"])
def test_a_list_keeps_following_focus_as_keys_or_a_controller_move_it(
    lua: LuaRuntime, scripts: Path, input_type: int
) -> None:
    lua.execute(f"input_type = {input_type}")
    _open(lua, scripts, a="Lunerim", b="Lunerim")
    lua.execute("frames(); move_to(buttons[2])")
    assert lua.eval("on_focus_move()") == "follows"


def test_an_arrow_leaves_a_lit_build_to_the_game(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, a="Lunerim", b="Lunerim")
    lua.execute(f"frames(); focused = focused.rules[{_DOWN}]; had = focused")
    lua.execute("binds.UP_ARROW(); frames()")
    assert lua.eval("focused == had")


def test_an_arrow_with_no_list_open_does_nothing(lua: LuaRuntime, scripts: Path) -> None:
    _fill(lua, scripts)
    lua.execute("binds.LEFT_ARROW(); frames()")
    assert lua.eval("focused") is None


def test_an_input_change_with_no_list_open_moves_nothing(lua: LuaRuntime, scripts: Path) -> None:
    _fill(lua, scripts)
    lua.execute('fire("Modal_C:OnInputMethodChanged", {})')
    assert lua.eval("focused") is None


def _version(scripts: Path) -> str:
    return (scripts.parent / "version.txt").read_text().strip()


def _builds(scripts: Path) -> dict[str, object]:
    folder = scripts.parent / "Builds/Lune"
    return {path.name: json.loads(path.read_text()) for path in folder.iterdir()}


def _new_build(lua: LuaRuntime, scripts: Path, name: str | None = None, **files: str) -> None:
    """Open the list, start a new build, type a name if given, and confirm."""
    _open(lua, scripts, **files)
    lua.execute('click("New Build")')
    if name is not None:
        lua.execute(f"type_name([[{name}]])")
    lua.execute('click("Confirm")')


def test_a_new_build_holds_what_the_character_has_on(lua: LuaRuntime, scripts: Path) -> None:
    _new_build(lua, scripts)
    assert _builds(scripts)["build-1.json"] == {
        "$schema": "https://raw.githubusercontent.com/frankiethekneeman/e33-build-manager/"
        f"v{_version(scripts)}/schema/build.schema.json",
        "name": "Build 1",
        "character": "Lune",
        "loadout": {
            "weapon": "Potierim",
            "pictos": ["AutoShell"],
            "luminas": ["OldLumina"],
            "skills": ["OldSkill"],
        },
    }


def test_a_new_build_is_listed_at_once(lua: LuaRuntime, scripts: Path) -> None:
    lua.execute("learnt.OldLumina = true; costs.OldLumina = 1; unlocked[1].SkillType = 1")
    _new_build(lua, scripts, "Boss")
    assert "Lune Builds\n1\n1\nBoss" in _popup(lua)


def test_a_saved_build_can_be_worn_again(lua: LuaRuntime, scripts: Path) -> None:
    lua.execute("learnt.OldLumina = true; costs.OldLumina = 1")
    _new_build(lua, scripts, "Boss", a="Lunerim")
    lua.execute('click("a"); click("Builds"); click("Boss")')
    assert _read(lua, "weapon") == "Potierim"
    assert _read(lua, "pictos") == "AutoShell"


def test_the_name_window_is_ours_to_read(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts)
    lua.execute('click("New Build")')
    assert _popup(lua) == "Build 1\nSave Build"


@pytest.mark.parametrize("name", ["a", "   "], ids=["taken", "blank"])
def test_an_unusable_name_is_put_back(lua: LuaRuntime, scripts: Path, name: str) -> None:
    _open(lua, scripts, a="Lunerim")
    lua.execute(f'click("New Build"); type_name("{name}")')
    assert lua.eval("typed()") == "Build 1"
    assert list(_builds(scripts)) == ["a.json"]


@pytest.mark.parametrize(
    ("name", "reason"),
    [
        ("a", "Lune already has a build called “a”"),
        ("Ours", "There is already a shared build called “Ours”"),
        ("  ", "A build needs a name"),
    ],
    ids=["taken", "shared", "blank"],
)
def test_a_build_name_that_cannot_be_used_says_why(
    lua: LuaRuntime, scripts: Path, name: str, reason: str
) -> None:
    _share(
        lua,
        scripts,
        json.dumps({"name": "Ours", "loadout": {"pictos": [], "luminas": [], "skills": []}}),
    )
    _open(lua, scripts, a="Lunerim")
    lua.execute(f'click("New Build"); type_name("{name}")')
    assert lua.eval("toasts[#toasts]") == reason


def test_confirming_a_taken_name_saves_nothing(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, a="Lunerim")
    lua.execute('click("New Build"); open_window.GearSetEditableName.SetSetID(nil, "a")')
    lua.execute('click("Confirm")')
    assert list(_builds(scripts)) == ["a.json"]
    assert "Save Build" in _popup(lua)


def test_a_new_build_never_writes_over_a_file(lua: LuaRuntime, scripts: Path) -> None:
    _fill(lua, scripts, a="Lunerim")
    folder = scripts.parent / "Builds/Lune"
    (folder / "boss.json").write_text("something else")
    lua.execute('open_builds(); click("New Build"); type_name("Boss"); click("Confirm")')
    assert (folder / "boss.json").read_text() == "something else"
    assert (folder / "boss-2.json").exists()


@pytest.mark.parametrize(
    ("name", "file"),
    [
        ("Boss: phase 2!", "boss-phase-2.json"),
        ("CON", "build-con.json"),
        ("\u00e9\u00e9", "build.json"),
    ],
)
def test_a_build_file_is_named_safely(lua: LuaRuntime, scripts: Path, name: str, file: str) -> None:
    _new_build(lua, scripts, name)
    assert list(_builds(scripts)) == [file]


def test_cancelling_a_new_build_goes_back_to_the_list(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts)
    lua.execute('click("New Build"); click("Cancel")')
    assert "Lune Builds" in _popup(lua)
    assert not _builds(scripts)


def _delete(lua: LuaRuntime, scripts: Path, point: str) -> None:
    """Open a list of two builds, highlight as `point` says, and press Delete."""
    _open(lua, scripts, a="Lunerim", b="Lunerim")
    lua.execute(f'{point}; click("Delete")')


@pytest.mark.parametrize(
    ("point", "name"),
    [
        ("focused = nil; hovered = buttons[2]", "b"),
        ("hovered = buttons[2]", "b"),
        ("focused = buttons[1]", "a"),
    ],
    ids=["hovered", "hovered over focused", "focused"],
)
def test_delete_asks_about_the_highlighted_build(
    lua: LuaRuntime, scripts: Path, point: str, name: str
) -> None:
    _delete(lua, scripts, point)
    assert _popup(lua) == f"Delete build\nDelete “{name}”?\nDelete"
    # As the game asks before deleting a Lumina set.
    assert lua.eval("open_window.kind") == 2
    assert lua.eval("open_window.hold") is True


def test_confirming_deletes_only_that_build(lua: LuaRuntime, scripts: Path) -> None:
    _delete(lua, scripts, "hovered = buttons[2]")
    lua.execute('hovered = nil; click("Hold")')
    assert list(_builds(scripts)) == ["a.json"]
    assert "Lune Builds\n1\n1" in _popup(lua)


def test_an_answer_to_one_of_the_games_own_questions_is_ignored(
    lua: LuaRuntime, scripts: Path
) -> None:
    _delete(lua, scripts, "hovered = buttons[2]")
    lua.execute(
        "for path, callback in pairs(hooks) do\n"
        '    if path:match("NotifyUserResponse$") then\n'
        '        local other = fake_widget("WBP_ModalPopup_C")\n'
        "        local function get(value) return { get = function() return value end } end\n"
        "        callback(get(other), get(1))\n"
        "    end\n"
        "end\n"
        "frames()"
    )
    assert sorted(_builds(scripts)) == ["a.json", "b.json"]
    assert "Delete build" in _popup(lua)


def test_cancelling_a_delete_keeps_the_build(lua: LuaRuntime, scripts: Path) -> None:
    _delete(lua, scripts, "hovered = buttons[2]")
    lua.execute('click("Cancel")')
    assert sorted(_builds(scripts)) == ["a.json", "b.json"]
    assert "Lune Builds" in _popup(lua)


def test_delete_with_nothing_highlighted_asks_which(lua: LuaRuntime, scripts: Path) -> None:
    _delete(lua, scripts, "focused = nil")
    assert "Delete which build?" in _popup(lua)
    lua.execute('click("b")')
    assert "Delete “b”?" in _popup(lua)
    assert _read(lua, "weapon") == "Potierim"


def test_delete_again_stops_choosing(lua: LuaRuntime, scripts: Path) -> None:
    _delete(lua, scripts, "focused = nil")
    lua.execute('focused = nil; click("Delete"); click("b")')
    assert _read(lua, "weapon") == "Lunerim"


def test_the_delete_prompt_shows_the_games_delete_key(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, a="Lunerim")
    assert lua.eval("prompt_key") == "CommonUI_Navigation_Modal_Delete"


def test_the_delete_button_has_no_banner(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, a="Lunerim")
    assert lua.eval("top_window().BackButton.parent.children[3].Background.visibility") == 1


def test_every_prompt_finds_the_background_it_hides(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, a="Lunerim")
    assert "found no background" not in str(lua.eval('table.concat(lines, "\\n")'))


def test_there_is_nothing_to_delete_without_builds(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts)
    with pytest.raises(LuaError, match="no button says Delete"):
        lua.execute('click("Delete")')


@pytest.mark.parametrize(
    "opened",
    ['click("New Build")', 'hovered = buttons[1]; click("Delete")'],
    ids=["naming", "deleting"],
)
@pytest.mark.parametrize(
    "leave",
    [
        'click("Builds")',
        'fire("Modal_C:BP_OnDeactivated", open_window)',
        'fire("Popup_C:BP_OnDeactivated", open_window)',
        'fire("Container_C:BP_OnDeactivated", {})',
        'shown.HardcodedNameID = FName("Sciel"); show_overview()',
    ],
    ids=["button", "game closed it", "game closed popup", "menu closed", "other character"],
)
def test_the_second_windows_close_too(
    lua: LuaRuntime, scripts: Path, opened: str, leave: str
) -> None:
    _open(lua, scripts, a="Lunerim")
    lua.execute(f"{opened}; {leave}")
    assert not _popup(lua)
    assert list(_builds(scripts)) == ["a.json"]


def test_no_list_is_opened_over_someone_else_after_a_delete(lua: LuaRuntime, scripts: Path) -> None:
    _delete(lua, scripts, "hovered = buttons[1]")
    lua.execute('shown.HardcodedNameID = FName("Sciel"); click("Hold")')
    assert list(_builds(scripts)) == ["b.json"]
    assert not _popup(lua)


def test_a_right_click_on_a_build_asks_to_delete_it(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, a="Lunerim", b="Lunerim")
    lua.execute("hovered = buttons[2]; binds.RIGHT_MOUSE_BUTTON()")
    assert "Delete “b”?" in _popup(lua)
    assert sorted(_builds(scripts)) == ["a.json", "b.json"]


@pytest.mark.parametrize(
    "point",
    ["hovered = nil", "hovered = buttons[2]", 'click("Builds"); hovered = buttons[1]'],
    ids=["on nothing, with a build focused", "on New Build", "with the list closed"],
)
def test_a_right_click_elsewhere_asks_nothing(lua: LuaRuntime, scripts: Path, point: str) -> None:
    _open(lua, scripts, a="Lunerim")
    lua.execute(f"{point}; binds.RIGHT_MOUSE_BUTTON()")
    assert "Delete build" not in _popup(lua)


def _shown(lua: LuaRuntime, prompt: str) -> object:
    lua.execute("frames()")
    return lua.eval(f"shows({prompt})")


@pytest.mark.parametrize(
    ("steering", "key"),
    [
        ("navigating = true", "R"),
        ("navigating = false", "right mouse"),
        ("input_type = 1", "its own"),
    ],
    ids=["keys", "mouse", "controller"],
)
def test_the_delete_prompt_shows_how_to_press_it(
    lua: LuaRuntime, scripts: Path, steering: str, key: str
) -> None:
    lua.execute(steering)
    _open(lua, scripts, a="Lunerim")
    assert _shown(lua, "delete_prompt") == key


def test_an_arrow_brings_back_the_delete_key(lua: LuaRuntime, scripts: Path) -> None:
    lua.execute("navigating = false")
    _open(lua, scripts, a="Lunerim")
    lua.execute("frames(); binds.DOWN_ARROW()")
    assert _shown(lua, "delete_prompt") == "R"


@pytest.mark.parametrize("button", [1, 3, 4], ids=["a build", "Back", "Delete"])
def test_the_mouse_moving_on_to_a_button_brings_back_its_icon(
    lua: LuaRuntime, scripts: Path, button: int
) -> None:
    _open(lua, scripts, a="Lunerim")
    lua.execute(f"frames(); point_at(buttons[{button}])")
    assert _shown(lua, "delete_prompt") == "right mouse"


def test_the_mouse_over_the_games_own_buttons_changes_nothing(
    lua: LuaRuntime, scripts: Path
) -> None:
    _open(lua, scripts, a="Lunerim")
    lua.execute('frames(); elsewhere = fake_widget("WBP_BaseButton_C")')
    lua.execute("elsewhere.IsHovered = function() return true end; point_at(elsewhere)")
    assert _shown(lua, "delete_prompt") == "R"


@pytest.mark.parametrize(
    "point",
    [
        'focused = buttons[1]; click("Delete")',
        'navigating = false; hovered = buttons[1]; click("Delete")',
    ],
    ids=["keyboard", "R while on the mouse"],
)
def test_a_delete_asked_for_by_key_is_answered_by_key(
    lua: LuaRuntime, scripts: Path, point: str
) -> None:
    _open(lua, scripts, a="Lunerim")
    lua.execute(f"{point}; frames()")
    assert lua.eval("focused == open_window.HoldConfirmButton")
    assert _shown(lua, "open_window.HoldConfirmActionBinding") == "nothing"
    assert _shown(lua, "open_window.CancelActionBinding") == "its own"


def test_a_confirmation_follows_the_mouse_and_the_arrows(lua: LuaRuntime, scripts: Path) -> None:
    lua.execute("navigating = false")
    _open(lua, scripts, a="Lunerim")
    lua.execute("focused = nil; hovered = buttons[1]; binds.RIGHT_MOUSE_BUTTON(); frames()")
    assert lua.eval("focused") is None
    assert _shown(lua, "open_window.HoldConfirmActionBinding") == "its own"
    lua.execute("binds.LEFT_ARROW()")
    assert _shown(lua, "open_window.HoldConfirmActionBinding") == "nothing"
    assert lua.eval("focused == open_window.HoldConfirmButton")
    lua.execute("point_at(open_window.CancelButton)")
    assert _shown(lua, "open_window.HoldConfirmActionBinding") == "its own"


def test_escape_cancels_a_delete(lua: LuaRuntime, scripts: Path) -> None:
    _delete(lua, scripts, "hovered = buttons[2]")
    lua.execute("binds.ESCAPE(); frames()")
    assert sorted(_builds(scripts)) == ["a.json", "b.json"]
    assert "Lune Builds" in _popup(lua)


def test_escape_leaves_the_list_to_the_game(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, a="Lunerim")
    lua.execute("binds.ESCAPE(); frames()")
    assert "Lune Builds" in _popup(lua)


def test_no_window_of_ours_runs_the_games_own_handlers(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, a="Lunerim")
    lua.execute('click("New Build"); click("Cancel"); click("Delete"); click("Cancel")')
    assert lua.eval("create_sets_opened") == 0


def test_there_is_nothing_to_view_when_every_build_loads(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, a="Lunerim")
    assert "Failed Loads" not in _popup(lua)


def test_failed_loads_shows_each_file_and_why(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, a="Lunerim", bad="Nothing", junk=None)
    lua.execute('click("Failed Loads (2)"); frames()')
    shown = _popup(lua)
    assert "Lune Failed Loads" in shown
    assert "bad.json\nWeapon “Nothing” is not owned" in shown
    assert "junk.json" in shown
    assert ".lua:" not in shown


@pytest.mark.parametrize(
    "leave",
    [
        'click("Back")',
        'open_window.DeactivateWidget(); fire("Modal_C:BP_OnDeactivated", open_window)',
    ],
    ids=["Back", "closed by the game"],
)
def test_leaving_failed_loads_goes_back_to_the_list(
    lua: LuaRuntime, scripts: Path, leave: str
) -> None:
    _open(lua, scripts, a="Lunerim", bad="Nothing")
    lua.execute(f'click("Failed Loads (1)"); frames(); {leave}; frames()')
    assert "Lune Builds" in _popup(lua)


def test_the_directions_move_down_the_failed_loads(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, a="Nothing", b="Nothing")
    lua.execute('click("Failed Loads (2)"); frames()')
    lua.execute(f"first = focused; focused = focused.rules[{_DOWN}]")
    lua.execute(f"second = focused; focused = focused.rules[{_DOWN}]")
    assert lua.eval("first ~= second and focused == second")


def test_the_reasons_are_in_body_text(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, a="Nothing")
    lua.execute('click("Failed Loads (1)"); frames()')
    assert lua.eval("notes[1].style") == "body style"


def _share(lua: LuaRuntime, scripts: Path, content: str | None = None) -> Path:
    """Register the Everyone folder, as shipped or holding one file of `content`."""
    folder = scripts.parent / "Builds/Everyone"
    if content is not None:
        (folder / "empty.json").write_text(content)
    lua.execute(f'list_folder("Everyone", [[{folder}]])')
    return folder


def test_everyones_builds_are_offered_and_keep_the_weapon(lua: LuaRuntime, scripts: Path) -> None:
    _share(lua, scripts)
    _open(lua, scripts)
    lua.execute('click("Empty")')
    assert _read(lua, "weapon") == "Potierim"
    assert _read(lua, "pictos") == ""
    assert _read(lua, "skills") == ""
    assert _read(lua, "passives") == "PotierimPassive"


def test_a_characters_own_build_hides_everyones_of_that_name(
    lua: LuaRuntime, scripts: Path
) -> None:
    _share(lua, scripts)
    folder = scripts.parent / "Builds/Lune"
    _fill(lua, scripts)
    loadout = {"weapon": "Lunerim", "pictos": [], "luminas": [], "skills": []}
    mine = {"name": "Empty", "character": "Lune", "loadout": loadout}
    (folder / "mine.json").write_text(json.dumps(mine))
    lua.execute('open_builds(); click("Empty")')
    assert _read(lua, "weapon") == "Lunerim"


def test_a_shared_file_that_cannot_be_read_is_a_failed_load(lua: LuaRuntime, scripts: Path) -> None:
    _share(lua, scripts, '{"name": "x", "character": "Lune", "loadout": {}}')
    _open(lua, scripts)
    lua.execute('click("Failed Loads (1)"); frames()')
    assert "names no character" in _popup(lua)


def test_deleting_everyones_build_says_who_loses_it(lua: LuaRuntime, scripts: Path) -> None:
    folder = _share(lua, scripts)
    _open(lua, scripts)
    lua.execute('hovered = buttons[1]; click("Delete")')
    assert "Delete “Empty” for every character?" in _popup(lua)
    lua.execute('click("Hold")')
    assert not list(folder.iterdir())


def test_a_new_build_cannot_take_a_shared_name(lua: LuaRuntime, scripts: Path) -> None:
    _share(lua, scripts)
    _open(lua, scripts)
    lua.execute('click("New Build"); type_name("Empty")')
    assert lua.eval("typed()") == "Build 1"


def test_saving_makes_the_characters_folder(lua: LuaRuntime, scripts: Path) -> None:
    _fill(lua, scripts)
    lua.execute('shown.HardcodedNameID = FName("Sciel")')
    lua.execute('open_builds(); click("New Build"); type_name("Mine"); click("Confirm")')
    saved = json.loads((scripts.parent / "Builds/Sciel/mine.json").read_text())
    assert saved["character"] == "Sciel"
    assert "Sciel Builds\n1\n1\nMine" in _popup(lua)


def test_builds_are_found_in_the_game_pass_layout(lua: LuaRuntime, scripts: Path) -> None:
    lua.execute('binaries_name = "WinGDK"')
    _open(lua, scripts, a="Lunerim")
    assert "Lune Builds\n1\n1\na" in _popup(lua)


def _log_on_load(lua: LuaRuntime, scripts: Path) -> str:
    lua.execute("logged = {}; print = function(line) logged[#logged + 1] = line end")
    _fill(lua, scripts)
    return str(lua.eval("table.concat(logged)"))


def test_loading_logs_the_version_in_version_txt(lua: LuaRuntime, scripts: Path) -> None:
    (scripts.parent / "version.txt").write_text("9.8.7\n")
    assert "[BuildManager] 9.8.7 loaded\n" in _log_on_load(lua, scripts)


def test_the_mod_loads_without_its_version_file(lua: LuaRuntime, scripts: Path) -> None:
    (scripts.parent / "version.txt").unlink()
    assert "[BuildManager] (version unknown) loaded\n" in _log_on_load(lua, scripts)


def test_a_characters_failed_loads_offers_no_edit(lua: LuaRuntime, scripts: Path) -> None:
    _open(lua, scripts, bad="Nothing")
    lua.execute('click("Failed Loads (1)"); frames()')
    assert "Edit" not in _popup(lua).split("\n")


@pytest.mark.parametrize(
    ("thing", "shown", "loadout", "problem"),
    [
        (
            "Nothing",
            "Blunt Blade",
            _loadout(weapon="Nothing"),
            "Weapon “Blunt Blade” (Nothing) is not owned",
        ),
        (
            "Nothing",
            "Lost Charm",
            _loadout(pictos=["Nothing"]),
            "Picto “Lost Charm” (Nothing) is not owned",
        ),
        (
            "Dodge",
            "Quick Feet",
            _loadout(pictos=["Dodge"]),
            "Picto “Quick Feet” (Dodge) is worn by Sciel",
        ),
        ("Sciel", "Sciel the Kind", _loadout(pictos=["Dodge"]), "worn by Sciel the Kind (Sciel)"),
        (
            "Mayhem",
            "Utter Chaos",
            _loadout(skills=["Mayhem"]),
            "Skill “Utter Chaos” (Mayhem) is not learned",
        ),
        (
            "Tremor",
            "Big Shake",
            _loadout(skills=["Tremor"]),
            "“Big Shake” (Tremor) is a Gradient Attack",
        ),
        (
            "Nothing",
            "Unseen",
            _loadout(luminas=["Nothing"]),
            "Picto “Unseen” (Nothing) is not mastered",
        ),
        (
            "Dodger",
            "Nimble",
            _loadout(luminas=["Dodger", "Dodger"]),
            "“Nimble” (Dodger) is listed twice in luminas",
        ),
    ],
    ids=[
        "an unowned weapon",
        "an unowned Picto",
        "a worn Picto",
        "its wearer",
        "a skill on the tree",
        "a learned skill",
        "a Lumina",
        "one listed twice",
    ],
)
def test_a_problem_gives_the_name_on_screen_then_the_one_a_file_uses(
    lua: LuaRuntime, thing: str, shown: str, loadout: str, problem: str
) -> None:
    lua.execute(f'sciel_worn.pictos[0] = "Dodge"; display_names["{thing}"] = "{shown}"')
    assert problem in _validate(lua, loadout)


def _about(kind: str, **fields: object) -> dict[str, object]:
    return {"kind": kind, "character": "Lune"} | fields


@pytest.mark.parametrize(
    ("loadout", "problem"),
    [
        (
            _loadout(weapon="Nothing"),
            _about("not_owned", equippable={"type": "weapon", "id": "Nothing"}),
        ),
        (
            _loadout(pictos=["Dodge"]),
            _about("worn", equippable={"type": "picto", "id": "Dodge"}, wearers=["Sciel"]),
        ),
        (
            _loadout(pictos=["a", "b", "c", "d"]),
            _about("too_many", list="pictos", count=4, limit=3),
        ),
    ],
    ids=["a thing", "a worn Picto", "a count"],
)
def test_validate_says_what_is_wrong_and_what_with(
    lua: LuaRuntime, loadout: str, problem: dict[str, object]
) -> None:
    lua.execute('sciel_worn.pictos[0] = "Dodge"')
    assert problem in _problems(lua, _change(loadout))


def test_validate_judges_by_the_progress_it_is_handed_and_not_by_the_game(
    lua: LuaRuntime,
) -> None:
    # The game holds Dodge, and the progress handed over does not.
    lua.execute("""
        progress = require("progress").read()
        progress.item = function() end
    """)
    loadout = '{ pictos = { "Dodge" }, luminas = {}, skills = {} }'
    found = _problems(lua, f'validate.loadout("Lune", {loadout}, progress)')
    assert [problem["kind"] for problem in found] == ["not_owned"]


def test_judging_a_change_leaves_what_was_read_as_it_was(lua: LuaRuntime) -> None:
    unread = '{ kind = "unchecked", character = "Sciel", message = "Gone" }'
    lua.execute(f"base = {{ characters = {{}}, unread = {{ {unread} }} }}")
    lua.execute('base.progress = require("progress").read()')
    changes = f'{{ {{ character = "Lune", loadout = {_loadout()} }} }}'
    lua.execute(f'require("equipped").problems(base, {changes})')
    assert lua.eval("base.unread[1].in_party") is None


def _audit(lua: LuaRuntime) -> str:
    return str(
        lua.eval(
            'table.concat(require("problems").describe_all(require("equipped").audit()), "; ")'
        )
    )


def test_an_audit_passes_what_everyone_has_on(lua: LuaRuntime) -> None:
    assert not _audit(lua)


def test_an_audit_passes_what_the_mod_itself_put_on(lua: LuaRuntime) -> None:
    _apply(lua, _loadout())
    assert not _audit(lua)


def test_an_audit_names_whose_loadout_it_refuses(lua: LuaRuntime) -> None:
    lua.execute('sciel_worn.weapon = "Nothing"')
    assert _audit(lua) == "Sciel: Weapon “Nothing” is not owned"


def test_an_audit_logs_what_it_refuses_as_a_bug(lua: LuaRuntime) -> None:
    lua.execute('sciel_worn.weapon = "Nothing"; require("equipped").audit()')
    logged = str(lua.eval('table.concat(lines, "\\n")'))
    assert "this is a bug" in logged
    assert "Sciel: Weapon “Nothing” is not owned" in logged


def test_an_audit_reports_a_loadout_it_cannot_read(lua: LuaRuntime) -> None:
    lua.execute('FindAllOf("BP_CharacterData_C")[2].SkillGraphSystem.IsValid = function() end')
    assert "Could not check" in _audit(lua)


def test_opening_a_list_of_builds_audits_what_everyone_has_on(
    lua: LuaRuntime, scripts: Path
) -> None:
    lua.execute('sciel_worn.weapon = "Nothing"')
    _open(lua, scripts, a="Lunerim")
    logged = str(lua.eval('table.concat(lines, "\\n")'))
    assert "this is a bug" in logged


def _party_problems(lua: LuaRuntime, loadout: str) -> list[dict[str, object]]:
    members = ", ".join(
        f'{{ character = "{character}", loadout = {loadout} }}' for character in ("Lune", "Sciel")
    )
    found = f'require("parties").problems(require("equipped").read(), {{ {members} }})'
    return _problems(lua, found)


def _wanting(lua: LuaRuntime, *characters: str) -> list[dict[str, object]]:
    """Ask what stops these characters all wearing the Picto Fresh."""
    loadout = _loadout(pictos=["Fresh"], luminas=[])
    members = ", ".join(f'{{ character = "{name}", loadout = {loadout} }}' for name in characters)
    found = f'require("parties").problems(require("equipped").read(), {{ {members} }})'
    return _problems(lua, found)


def test_a_picto_three_want_is_one_problem_naming_all_of_them(lua: LuaRuntime) -> None:
    lua.execute('join("Maelle")')
    assert _wanting(lua, "Lune", "Sciel", "Maelle") == [
        {
            "kind": "wanted_by_several",
            "equippable": {"type": "picto", "id": "Fresh"},
            "wearers": ["Lune", "Sciel", "Maelle"],
        }
    ]


def test_a_picto_two_want_and_a_third_wears_names_all_three(lua: LuaRuntime) -> None:
    lua.execute('join("Maelle"); FindAllOf("BP_CharacterData_C")[3].worn.pictos[0] = "Fresh"')
    assert [each["wearers"] for each in _wanting(lua, "Lune", "Sciel")] == [
        ["Lune", "Sciel", "Maelle"]
    ]


def test_a_party_marks_whose_loadout_a_problem_is_with(lua: LuaRuntime) -> None:
    problems = _party_problems(lua, _loadout(weapon="Nothing"))
    problem = _about("not_owned", equippable={"type": "weapon", "id": "Nothing"}, in_party=True)
    assert problem in problems


def test_a_party_names_both_who_want_one_picto(lua: LuaRuntime) -> None:
    problems = _party_problems(lua, _loadout(pictos=["Fresh"]))
    assert {
        "kind": "wanted_by_several",
        "equippable": {"type": "picto", "id": "Fresh"},
        "wearers": ["Lune", "Sciel"],
    } in problems
