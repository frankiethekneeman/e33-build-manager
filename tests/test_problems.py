"""What was refused, as data, and the words put to it."""

from pathlib import Path

import pytest
from lupa.lua54 import LuaRuntime

_ROOT = Path(__file__).resolve().parents[1]

_PICTO = 'equippable = { type = "picto", id = "Nothing" }'
_WEAPON = 'equippable = { type = "weapon", id = "Nothing" }'
_SKILL = 'equippable = { type = "skill", id = "Nothing" }, character = "Lune"'
_LUMINA = 'equippable = { type = "lumina", id = "Nothing" }'
_BOSS = 'character = "Lune", name = "Boss"'

_WORDS = {
    "character_not_found": ('character = "Nobody"', "Nobody was not found"),
    "no_such_character": ('character = "Nobody"', "You have no character called Nobody"),
    "not_owned": (_WEAPON, "Weapon “Nothing” is not owned"),
    "not_wieldable": (_WEAPON, "“Nothing” is not a weapon this character can use"),
    "not_a_picto": (_PICTO, "“Nothing” is not a Picto"),
    "listed_twice": (_LUMINA, "“Nothing” is listed twice in luminas"),
    "too_many": ('list = "pictos", count = 4, limit = 3', "There are 4 Pictos and room for 3"),
    "worn": (f'{_PICTO}, wearers = {{ "Sciel" }}', "Picto “Nothing” is worn by Sciel"),
    "wanted_by_several": (
        f'{_PICTO}, wearers = {{ "Lune", "Sciel", "Maelle" }}',
        "Picto “Nothing” is wanted by Lune, Sciel and Maelle",
    ),
    "not_learned": (_SKILL, "Skill “Nothing” is not learned"),
    "gradient": (_SKILL, "“Nothing” is a Gradient Attack and takes no skill slot"),
    "picto_and_lumina": (_LUMINA, "“Nothing” is both a Picto and a Lumina"),
    "not_mastered": (
        _LUMINA,
        "Picto “Nothing” is not mastered, so it is not available as a Lumina",
    ),
    "over_budget": ("count = 9, limit = 5", "The Luminas cost 9 and there are 5 points"),
    "no_build": (_BOSS, "Lune has no build called “Boss”"),
    "several_builds": (_BOSS, "Lune has more than one build called “Boss”"),
    "no_weapon": ('character = "Lune"', "Lune has no weapon to save"),
    "unnamed_build": ("", "A build needs a name"),
    "unnamed_party": ("", "A party build needs a name"),
    "empty_party": ("", "A party build needs someone in it"),
    "name_taken": (_BOSS, "Lune already has a build called “Boss”"),
    "shared_name_taken": ('name = "Boss"', "There is already a shared build called “Boss”"),
    "party_name_taken": ('name = "Boss"', "There is already a party build called “Boss”"),
    "unchecked": ('message = "Boom"', "Could not check: Boom"),
    "error": ('message = "Boom"', "Boom"),
}


@pytest.fixture
def lua() -> LuaRuntime:
    runtime = LuaRuntime(unpack_returned_tuples=True)
    runtime.execute(f"package.path = [[{_ROOT}/mod/BuildManager/Scripts/?.lua;]] .. package.path")
    runtime.execute((_ROOT / "tests/fake_ue4ss.lua").read_text())
    runtime.execute('problems = require("problems")')
    return runtime


@pytest.mark.parametrize(("kind", "case"), _WORDS.items(), ids=_WORDS)
def test_describe_words_each_kind_of_problem(
    lua: LuaRuntime, kind: str, case: tuple[str, str]
) -> None:
    fields, words = case
    assert lua.eval(f'problems.describe({{ kind = "{kind}", {fields} }})') == words


def test_describe_names_everyone_who_wears_a_thing(lua: LuaRuntime) -> None:
    problem = f'{{ kind = "worn", {_PICTO}, wearers = {{ "Lune", "Sciel" }} }}'
    assert lua.eval(f"problems.describe({problem})") == "Picto “Nothing” is worn by Lune and Sciel"


def test_describe_says_whose_problem_it_is_for_one_of_a_party(lua: LuaRuntime) -> None:
    problem = f'{{ kind = "not_owned", {_WEAPON}, character = "Lune", in_party = true }}'
    assert lua.eval(f"problems.describe({problem})") == "Lune: Weapon “Nothing” is not owned"


def test_caught_keeps_a_thrown_problem_as_it_is(lua: LuaRuntime) -> None:
    lua.execute('thrown = problems.throwable({ kind = "no_weapon", character = "Sciel" })')
    assert lua.eval("problems.caught(select(2, pcall(error, thrown))) == thrown")


def test_caught_makes_any_other_error_a_problem_with_its_message(lua: LuaRuntime) -> None:
    lua.execute('caught = problems.caught("load.lua:3: bad thing")')
    assert (lua.eval("caught.kind"), lua.eval("caught.message")) == ("error", "Bad thing")


def test_a_thrown_problem_that_nothing_catches_reads_as_its_words(lua: LuaRuntime) -> None:
    thrown = 'problems.throwable({ kind = "no_weapon", character = "Sciel" })'
    assert lua.eval(f"tostring({thrown})") == "Sciel has no weapon to save"
