"""Each shipped error build must be refused, for the reason its file name gives."""

from pathlib import Path

import pytest
from lupa.lua54 import LuaRuntime

_ROOT = Path(__file__).resolve().parents[1]
_MOD = _ROOT / "mod/BuildManager"
_FOLDER = _ROOT / "tests/fixtures/Lune"

# The parts of the real game that these builds name.
_WORLD = """
owned = { "Coralim", "Jarum", "AutoShell", "CounterUpdragdeA", "InitialAp+1D", "Dodger",
          "ProtectingHeal", "Scythe" }
foreign = { Jarum = true }
pictos_by_id = { AutoShell = true, CounterUpdragdeA = true, ["InitialAp+1D"] = true,
                 Dodger = true, ProtectingHeal = true }
costs = { SimpleBreaker = 1, AutoShell = 10, ["InitialAp+1D"] = 20, Confident = 20,
          ["InitialAp+1C"] = 15, ["AP+1Parry"] = 15, BurningMark = 15, AttackLifesteal = 15 }
learnt = { TimeTint = false }
for id in pairs(costs) do learnt[id] = true end
sciel_worn.pictos[0] = "ProtectingHeal"
unlocked = {}
for i, id in ipairs({ "Wildfire", "Immolation", "IceGust", "Mayhem", "Electrify", "Rebirth",
                      "HealingLight", "Tremor" }) do
    unlocked[i] = { NameID = FName(id), SkillType = id == "Tremor" and 2 or 1 }
end
"""

_REASONS = {
    "broken-json": "expected",
    "duplicate-skill": "listed twice in skills",
    "foreign-weapon": "not a weapon this character can use",
    "gradient-in-slot": "Gradient Attack",
    "missing-skills-list": "needs a list of skills",
    "other-characters-skill": "Skill “BadOmen” is not learned",
    "over-budget": "cost 100",
    "picto-and-lumina": "both a Picto and a Lumina",
    "too-many-pictos": "There are 4 Pictos and room for 3",
    "too-many-skills": "7 skills and room for 6",
    "unmastered-lumina": "Picto “TimeTint” is not mastered",
    "unowned-picto": "Picto “NoSuchPicto” is not owned",
    "unowned-weapon": "Weapon “NoSuchWeapon” is not owned",
    "weapon-as-picto": "“Coralim” is not a Picto",
    "worn-picto": "worn by Sciel",
    "wrong-character": "is in the Lune folder",
}


@pytest.fixture
def lua() -> LuaRuntime:
    runtime = LuaRuntime(unpack_returned_tuples=True)
    runtime.execute(f"package.path = [[{_MOD / 'Scripts'}/?.lua;]] .. package.path")
    runtime.execute((_ROOT / "tests/fake_ue4ss.lua").read_text())
    runtime.execute(_WORLD)
    runtime.execute(f"load_build = dofile([[{_MOD / 'Scripts/load.lua'}]]).read")
    runtime.execute(
        "function refusals(path)"
        " local ok, character, loadout = pcall(load_build, path)"
        " if not ok then return character end"
        " local equipped = require('equipped')"
        " local changes = { { character = character, loadout = loadout } }"
        " local found = equipped.problems(equipped.read(), changes)"
        " return table.concat(require('problems').describe_all(found), '; ') end"
    )
    return runtime


def test_every_error_build_has_an_expected_reason() -> None:
    assert {p.stem.removeprefix("error-") for p in _FOLDER.glob("error-*.json")} == set(_REASONS)


@pytest.mark.parametrize(("slug", "reason"), _REASONS.items())
def test_error_build_is_refused_for_its_one_fault(lua: LuaRuntime, slug: str, reason: str) -> None:
    refusals = str(lua.eval(f"refusals([[{_FOLDER / f'error-{slug}.json'}]])"))
    assert reason in refusals
    assert "; " not in refusals
