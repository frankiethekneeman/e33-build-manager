import json
import shutil
from pathlib import Path

import pytest
from jsonschema import Draft7Validator
from lupa.lua54 import LuaRuntime
from referencing import Registry, Resource
from referencing.jsonschema import Schema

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
    runtime.execute(f'list_folder("Lune", [[{mod}/Builds/Lune]])')
    (mod / "Builds/Lune").mkdir(exist_ok=True)
    runtime.execute(f"dofile([[{mod}/Scripts/main.lua]]); start()")
    return runtime


def _export(lua: LuaRuntime, mod: Path) -> dict[str, object]:
    lua.execute('show_party(); click("Export Catalog")')
    catalog: dict[str, object] = json.loads((mod / "catalog.json").read_text())
    return catalog


def _find(entries: object, identifier: str) -> dict[str, object]:
    assert isinstance(entries, list)
    found: dict[str, object] = next(entry for entry in entries if entry["id"] == identifier)
    return found


def _by_id(entries: object) -> list[dict[str, str]]:
    """Put entries in an order to compare them in: the catalog promises none."""
    assert isinstance(entries, list)
    return sorted(entries, key=lambda entry: entry["id"])


def test_catalog_lists_every_character_once(lua: LuaRuntime, mod: Path) -> None:
    characters = _export(lua, mod)["characters"]
    assert isinstance(characters, list)
    assert sorted(entry["id"] for entry in characters) == ["Lune", "Sciel"]


def test_catalog_gives_a_characters_name_and_lumina_points(lua: LuaRuntime, mod: Path) -> None:
    lune = _find(_export(lua, mod)["characters"], "Lune")
    assert (lune["name"], lune["luminaPoints"]) == ("Lune", 10)


def test_catalog_lists_the_weapons_a_character_can_use_with_levels(
    lua: LuaRuntime, mod: Path
) -> None:
    lua.execute('display_names.Lunerim = "Lun\u00e9rim"; levels.Lunerim = 12')
    lune = _find(_export(lua, mod)["characters"], "Lune")
    weapon = _find(lune["weapons"], "Lunerim")
    assert (weapon["name"], weapon["level"]) == ("Lun\u00e9rim", 12)


@pytest.mark.parametrize("absent", ["OthersSword", "Dodge"], ids=["foreign weapon", "Picto"])
def test_catalog_leaves_out_of_weapons_what_cannot_be_wielded(
    lua: LuaRuntime, mod: Path, absent: str
) -> None:
    lune = _find(_export(lua, mod)["characters"], "Lune")
    assert isinstance(lune["weapons"], list)
    assert absent not in [weapon["id"] for weapon in lune["weapons"]]


def test_catalog_lists_learned_skills_without_gradient_attacks(lua: LuaRuntime, mod: Path) -> None:
    lua.execute('display_names.IceGust = "Ice Gale"')
    skills = _find(_export(lua, mod)["characters"], "Lune")["skills"]
    assert isinstance(skills, list)
    assert sorted(skill["id"] for skill in skills) == ["IceGust", "Immolation", "OldSkill"]


def test_catalog_describes_an_owned_picto(lua: LuaRuntime, mod: Path) -> None:
    lua.execute('display_names.AutoShell = "Auto Shell"; levels.AutoShell = 4')
    assert _find(_export(lua, mod)["pictos"], "AutoShell") == {
        "id": "AutoShell",
        "name": "Auto Shell",
        "level": 4,
        "cost": 10,
        "mastered": True,
        "stats": {},
        "description": "",
    }


def test_catalog_marks_an_unmastered_picto(lua: LuaRuntime, mod: Path) -> None:
    assert _find(_export(lua, mod)["pictos"], "Fresh")["mastered"] is False


def test_catalog_lists_the_mastered_luminas_with_costs(lua: LuaRuntime, mod: Path) -> None:
    lua.execute('display_names.Big = "Big One"')
    assert _by_id(_export(lua, mod)["luminas"]) == [
        {"id": "AutoShell", "name": "AutoShell", "cost": 10, "description": ""},
        {"id": "Big", "name": "Big One", "cost": 9, "description": ""},
        {"id": "Dodger", "name": "Dodger", "cost": 1, "description": ""},
        {"id": "OldLumina", "name": "OldLumina", "cost": 1, "description": ""},
    ]


def test_exporting_again_replaces_the_catalog(lua: LuaRuntime, mod: Path) -> None:
    (mod / "catalog.json").write_text("an older one, and longer than nothing")
    assert _export(lua, mod)["pictos"]


def test_exporting_says_where_the_file_is(lua: LuaRuntime, mod: Path) -> None:
    _export(lua, mod)
    assert lua.eval("toasts[#toasts]") == "Saved catalog.json in the BuildManager folder"


def test_a_failed_export_says_so_and_keeps_the_older_catalog(lua: LuaRuntime, mod: Path) -> None:
    (mod / "catalog.json").write_text("older")
    lua.execute('show_party(); FindFirstOf = nil; click("Export Catalog")')
    assert lua.eval("toasts[#toasts]") == "Export failed: see UE4SS.log"
    assert (mod / "catalog.json").read_text() == "older"


def test_the_party_screen_gets_one_export_prompt(lua: LuaRuntime) -> None:
    lua.execute("show_party()")
    lua.execute("leave_party(); show_party()")
    assert lua.eval("#party_root.children") == 2
    assert lua.eval("#party_root.children[2].children") == 2


def test_the_export_prompt_comes_before_party_builds(lua: LuaRuntime) -> None:
    lua.execute("show_party()")
    assert lua.eval("party_root.children[2].children[1] == hold_button")


def test_the_export_prompt_stays_when_party_builds_are_off(lua: LuaRuntime, mod: Path) -> None:
    (mod / "settings.json").write_text('{"partyBuilds": false}')
    assert _export(lua, mod)["pictos"]


@pytest.mark.parametrize(
    ("trait", "expected"),
    [
        ("hold_button.keys_held", True),
        ("hold_button.pad_held", True),
        ("hold_button.focusable", False),
        ("hold_button.action", "CommonUI_GameMenu_SortDropdown_ToggleDirection"),
        ("hold_button.parts[1].action", "CommonUI_GameMenu_SortDropdown_ToggleDirection"),
        ("hold_button.parts[2].text", "Export Catalog"),
        ("hold_button.parts[2].TextMaxDesiredWidth", 850),
        ("hold_button.Background.visibility", 1),
    ],
    ids=[
        "keys must be held",
        "controller must be held",
        "never takes focus",
        "its key",
        "the key shown",
        "its label",
        "on one line",
        "no banner behind it",
    ],
)
def test_the_export_prompt_is_set_up(lua: LuaRuntime, trait: str, expected: object) -> None:
    lua.execute("show_party()")
    assert lua.eval(trait) == expected


def test_the_ring_empties_once_exported(lua: LuaRuntime, mod: Path) -> None:
    _export(lua, mod)
    assert lua.eval("hold_button.parts[1].progress") == 0


def test_the_prompt_does_nothing_off_the_party_screen(lua: LuaRuntime, mod: Path) -> None:
    lua.execute('show_party(); party_open = false; click("Export Catalog")')
    assert not (mod / "catalog.json").exists()


def test_a_characters_list_has_no_export(lua: LuaRuntime) -> None:
    lua.execute("open_builds()")
    assert "Export Catalog" not in str(lua.eval("popup_text()"))


@pytest.mark.parametrize("info", ["KeyboardInputTypeInfo", "DefaultGamepadInputTypeInfo"])
def test_the_games_own_action_is_left_as_it_was(lua: LuaRuntime, info: str) -> None:
    lua.execute("show_party()")
    assert lua.eval(f"sort_row.{info}.bActionRequiresHold") is False
    assert lua.eval(f"sort_row.{info}.HoldTime") == 0.75


def test_keys_must_still_be_held_when_the_screen_comes_back(lua: LuaRuntime) -> None:
    # A screen that was rebuilt has bound its button afresh, to a row that allows a tap.
    lua.execute("show_party(); leave_party(); hold_button.keys_held = false; show_party()")
    assert lua.eval("hold_button.keys_held") is True


@pytest.mark.parametrize(("field", "value"), [("level", 12), ("skillPoints", 3)])
def test_catalog_gives_a_characters_progress(
    lua: LuaRuntime, mod: Path, field: str, value: int
) -> None:
    assert _find(_export(lua, mod)["characters"], "Lune")[field] == value


def test_catalog_lists_gradient_attacks_apart(lua: LuaRuntime, mod: Path) -> None:
    lua.execute('display_names.Tremor = "Quake"')
    lune = _find(_export(lua, mod)["characters"], "Lune")
    assert isinstance(lune["gradientAttacks"], list)
    assert [(a["id"], a["name"]) for a in lune["gradientAttacks"]] == [("Tremor", "Quake")]


def test_catalog_gives_the_current_party_in_order(lua: LuaRuntime, mod: Path) -> None:
    assert _export(lua, mod)["party"] == ["Sciel", "Lune"]


@pytest.mark.parametrize(
    ("carried", "count"),
    [('{ { "Consumable_LuminaPoint", 3 } }', 3), ("{}", 0)],
    ids=["some", "none"],
)
def test_catalog_counts_the_unused_colours_of_lumina(
    lua: LuaRuntime, mod: Path, carried: str, count: int
) -> None:
    lua.execute(f"carried = {carried}")
    assert _export(lua, mod)["coloursOfLumina"] == count


def test_catalog_lists_upgrade_materials_with_their_tiers(lua: LuaRuntime, mod: Path) -> None:
    lua.execute('display_names.UpgradeMaterial_Level1 = "Catalyst"')
    assert _by_id(_export(lua, mod)["upgradeMaterials"]) == [
        {"id": "UpgradeMaterial_Level1", "name": "Catalyst", "tier": 1, "count": 20},
        {"id": "UpgradeMaterial_Level2", "name": "UpgradeMaterial_Level2", "tier": 2, "count": 7},
    ]


def test_catalog_gives_monoco_no_points_and_no_tree(lua: LuaRuntime, mod: Path) -> None:
    lua.execute(
        'for _, data in ipairs(FindAllOf("BP_CharacterData_C")) do '
        'if data.HardcodedNameID:ToString() == "Sciel" '
        'then data.HardcodedNameID = FName("Monoco") end end'
    )
    monoco = _find(_export(lua, mod)["characters"], "Monoco")
    assert (monoco["skillPoints"], monoco["unlearnedSkills"]) == (None, [])


def _skill(
    lua: LuaRuntime, mod: Path, identifier: str, listed: str = "skills"
) -> dict[str, object]:
    return _find(_find(_export(lua, mod)["characters"], "Lune")[listed], identifier)


@pytest.mark.parametrize(
    ("field", "value"),
    [("apCost", 3), ("element", "Fire"), ("target", "AllEnemies")],
)
def test_catalog_says_what_a_skill_costs_and_hits(
    lua: LuaRuntime, mod: Path, field: str, value: object
) -> None:
    lua.execute("unlocked[2].BaseElementalType = 2; unlocked[2].TargetingType = 3")
    assert _skill(lua, mod, "Immolation")[field] == value


def test_catalog_gives_a_skills_description_without_markup(lua: LuaRuntime, mod: Path) -> None:
    lua.execute(
        "unlocked[2].Description = { ToString = function() "
        """return 'A  <Fire>burn</>. \\r\\n<img id="Burn"/><img id="Burn"/>: more.\\n' end }"""
    )
    assert _skill(lua, mod, "Immolation")["description"] == "A burn.\n[Burn][Burn]: more."


@pytest.mark.parametrize(
    ("made", "field", "value"),
    [
        (
            (
                '"StainsMechanic", { OverchargeRequiredStains = enum_map({ [2] = 2 }), '
                "ProducedStains = enum_map({ [3] = 1 }) }"
            ),
            "stains",
            {"upgradeNeeds": {"Fire": 2}, "produces": {"Ice": 1}},
        ),
        (
            '"MaskMechanic", { AnyMaskInList = enum_array({ 3, 5 }), AdvanceMeter = 4 }',
            "wheel",
            {"upgradedOn": ["Caster", "Almighty"], "turns": 4},
        ),
        (
            (
                '"ForetellMechanic", { RequiredForetellSumOnTargets = 0, '
                "RequiredForetellPerTarget = 5, RequiredForetellSumInBattle = 0, "
                "NoForetellOnTargets = false, ChargeType = 2 }"
            ),
            "foretell",
            {"charge": "Moon", "upgradeNeeds": {"perTarget": 5}},
        ),
        (
            '"PerfectionMechanic", { OverchargeMinimumRank = 3, OverchargeExactRank = 0 }',
            "rank",
            {"upgradeNeeds": {"atLeast": "B"}},
        ),
        (
            '"PerfectionMechanic", { OverchargeMinimumRank = 0, OverchargeExactRank = 2 }',
            "rank",
            {"upgradeNeeds": {"exactly": "C"}},
        ),
        (
            (
                '"StanceMechanic", { OverchargeStances = enum_array({ 2 }), '
                "CanSwitchToStances = enum_array({ 1 }) }"
            ),
            "stance",
            {"upgradedIn": ["Defensive"], "switchesTo": ["Offensive"]},
        ),
        ('"PerformBreakStun", {}', "breaks", True),
    ],
    ids=["stains", "wheel", "foretell", "rank or higher", "exact rank", "stance", "break"],
)
def test_catalog_says_how_a_skill_uses_its_owners_mechanic(
    lua: LuaRuntime, mod: Path, made: str, field: str, value: object
) -> None:
    lua.execute(f"mechanic(unlocked[2], {made})")
    assert _skill(lua, mod, "Immolation")[field] == value


def test_catalog_lists_the_unlearned_skills_on_the_tree(lua: LuaRuntime, mod: Path) -> None:
    lune = _find(_export(lua, mod)["characters"], "Lune")
    assert isinstance(lune["unlearnedSkills"], list)
    found = [(s["id"], s["unlockCost"], s["apCost"]) for s in lune["unlearnedSkills"]]
    assert sorted(found) == [("Mayhem", 4, 6), ("Wildfire", 2, 8)]


def test_catalog_links_an_unlearned_skill_to_its_neighbours(lua: LuaRuntime, mod: Path) -> None:
    linked = _skill(lua, mod, "Wildfire", "unlearnedSkills")["linkedTo"]
    assert isinstance(linked, list)
    assert set(linked) == {"Immolation", "Mayhem"}


@pytest.mark.parametrize(
    "node",
    ['{ "Hidden", 1, secret = true }', '{ "Hidden", 1, item = "Foot_Unmet" }'],
    ids=["secret", "needs an item not held"],
)
def test_catalog_keeps_hidden_skills_out(lua: LuaRuntime, mod: Path, node: str) -> None:
    lua.execute(
        f"table.insert(tree_nodes, {node}); table.insert(tree_edges, {{ 'Wildfire', 'Hidden' }})"
    )
    assert "Hidden" not in json.dumps(_export(lua, mod))


def test_catalog_lists_a_skill_whose_item_is_held(lua: LuaRuntime, mod: Path) -> None:
    lua.execute('table.insert(tree_nodes, { "Stomp", 0, item = "Gold" })')
    assert _skill(lua, mod, "Stomp", "unlearnedSkills")["requiresItem"] == "Gold"


@pytest.mark.parametrize("place", ["SkillComponents", "single"])
def test_catalog_finds_a_mechanic_wherever_the_skill_keeps_it(
    lua: LuaRuntime, mod: Path, place: str
) -> None:
    lua.execute(f'mechanic(unlocked[2], "PerformBreakStun", {{}}, "{place}")')
    assert _skill(lua, mod, "Immolation")["breaks"] is True


_ELEMENTS = "/Game/Gameplay/ElementalTypes/EAttackType.EAttackType"


def test_catalog_names_a_value_as_the_game_does(lua: LuaRuntime, mod: Path) -> None:
    lua.execute(f'enums["{_ELEMENTS}"][2] = "Flame"; unlocked[2].BaseElementalType = 2')
    assert _skill(lua, mod, "Immolation")["element"] == "Flame"


def test_catalog_leaves_out_a_value_the_game_calls_invalid(lua: LuaRuntime, mod: Path) -> None:
    assert "element" not in _skill(lua, mod, "Immolation")


def test_catalog_gives_the_number_when_the_game_has_no_name_for_it(
    lua: LuaRuntime, mod: Path
) -> None:
    lua.execute(
        f'enums["{_ELEMENTS}"] = nil; mechanic(unlocked[2], "StainsMechanic", '
        "{ OverchargeRequiredStains = enum_map({ [2] = 2 }), ProducedStains = enum_map({}) })"
    )
    assert _skill(lua, mod, "Immolation")["stains"] == {"upgradeNeeds": {"2": 2}, "produces": {}}


@pytest.mark.parametrize(
    ("made", "field", "value"),
    [
        (
            (
                '"StainsMechanic", { OverchargeRequiredStains = enum_map({}), '
                "ProducedStains = enum_map({}) }"
            ),
            "stains",
            {"upgradeNeeds": {}, "produces": {}},
        ),
        (
            '"MaskMechanic", { AnyMaskInList = enum_array({}), AdvanceMeter = 4 }',
            "wheel",
            {"upgradedOn": [], "turns": 4},
        ),
        (
            (
                '"ForetellMechanic", { RequiredForetellSumOnTargets = 0, '
                "RequiredForetellPerTarget = 0, RequiredForetellSumInBattle = 0, "
                "NoForetellOnTargets = false, ChargeType = 1 }"
            ),
            "foretell",
            {"charge": "Sun", "upgradeNeeds": {}},
        ),
        (
            '"PerfectionMechanic", { OverchargeMinimumRank = 0, OverchargeExactRank = 0 }',
            "rank",
            {"upgradeNeeds": {}},
        ),
        (
            (
                '"StanceMechanic", { OverchargeStances = enum_array({}), '
                "CanSwitchToStances = enum_array({}) }"
            ),
            "stance",
            {"upgradedIn": [], "switchesTo": []},
        ),
    ],
    ids=["stains", "wheel", "foretell", "rank", "stance"],
)
def test_catalog_shows_that_a_mechanic_record_lists_nothing(
    lua: LuaRuntime, mod: Path, made: str, field: str, value: object
) -> None:
    lua.execute(f"mechanic(unlocked[2], {made})")
    assert _skill(lua, mod, "Immolation")[field] == value


def _weapon(lua: LuaRuntime, mod: Path) -> dict[str, object]:
    return _find(_find(_export(lua, mod)["characters"], "Lune")["weapons"], "Lunerim")


def test_catalog_gives_a_weapons_element_and_current_scaling(lua: LuaRuntime, mod: Path) -> None:
    lua.execute("elements.Lunerim = 2; scalings.Lunerim = { [1] = 4, [3] = 5 }")
    weapon = _weapon(lua, mod)
    assert (weapon["element"], weapon["scaling"]) == ("Fire", {"Strength": "A", "Agility": "S"})


def test_catalog_gives_a_weapons_passives_with_their_unlock_levels(
    lua: LuaRuntime, mod: Path
) -> None:
    lua.execute("passive_texts.Lunerim_First = '<Fire>Burns</> on hit.'")
    assert _weapon(lua, mod)["passives"] == [
        {"id": "Lunerim_First", "description": "Burns on hit.", "unlockLevel": 4},
        {"id": "Lunerim_Second", "description": "", "unlockLevel": 10},
    ]


@pytest.mark.parametrize("form", ["table", "table by name"])
def test_catalog_reads_unlock_levels_however_the_game_answers(
    lua: LuaRuntime, mod: Path, form: str
) -> None:
    lua.execute(f'unlocks_as = "{form}"')
    passives = _weapon(lua, mod)["passives"]
    assert isinstance(passives, list)
    assert [passive["unlockLevel"] for passive in passives] == [4, 10]


def test_catalog_keeps_passives_when_the_game_will_not_give_levels(
    lua: LuaRuntime, mod: Path
) -> None:
    lua.execute("game_objects = {}")
    passives = _weapon(lua, mod)["passives"]
    assert isinstance(passives, list)
    assert [("unlockLevel" in passive) for passive in passives] == [False, False]


@pytest.mark.parametrize("listed", ["pictos", "luminas"])
def test_catalog_says_what_a_picto_or_lumina_does(lua: LuaRuntime, mod: Path, listed: str) -> None:
    lua.execute("passive_texts.AutoShell = '<Shell>Shell</> at start.\\nLasts 3 turns.'")
    found = _find(_export(lua, mod)[listed], "AutoShell")
    assert found["description"] == "Shell at start.\nLasts 3 turns."


def _as_monoco(lua: LuaRuntime) -> None:
    lua.execute(
        'for _, data in ipairs(FindAllOf("BP_CharacterData_C")) do '
        'if data.HardcodedNameID:ToString() == "Sciel" '
        'then data.HardcodedNameID = FName("Monoco") end end'
    )


def test_catalog_gives_the_order_of_monocos_masks(lua: LuaRuntime, mod: Path) -> None:
    _as_monoco(lua)
    monoco = _find(_export(lua, mod)["characters"], "Monoco")
    assert monoco["maskWheel"] == ["Balanced", "Balanced", "Heavy", "Almighty", "Caster"]


def test_catalog_leaves_out_a_wheel_it_cannot_read(lua: LuaRuntime, mod: Path) -> None:
    _as_monoco(lua)
    lua.execute("game_objects = {}")
    assert "maskWheel" not in _find(_export(lua, mod)["characters"], "Monoco")


def test_catalog_gives_a_wheel_to_monoco_alone(lua: LuaRuntime, mod: Path) -> None:
    assert "maskWheel" not in _find(_export(lua, mod)["characters"], "Lune")


def test_catalog_takes_unlock_levels_from_the_games_tiers(lua: LuaRuntime, mod: Path) -> None:
    lua.execute("tiers = { 5, 7, 19 }")
    passives = _weapon(lua, mod)["passives"]
    assert isinstance(passives, list)
    assert [passive["unlockLevel"] for passive in passives] == [6, 8]


def test_catalog_gives_what_a_picto_adds_at_its_level(lua: LuaRuntime, mod: Path) -> None:
    lua.execute("item_stats.AutoShell = { [1] = 355, [6] = 0, [8] = 71, [9] = 9.5 }")
    picto = _find(_export(lua, mod)["pictos"], "AutoShell")
    assert picto["stats"] == {"MaxHP": 355, "Speed": 71, "CriticalRate": 9.5}


def test_catalog_gives_what_a_weapon_adds_at_its_level(lua: LuaRuntime, mod: Path) -> None:
    lua.execute("item_stats.Lunerim = { [3] = 1200, [9] = 8 }")
    assert _weapon(lua, mod)["stats"] == {"PhysicalAttack": 1200, "CriticalRate": 8}


def test_catalog_gives_a_weapons_power_in_that_characters_hands(lua: LuaRuntime, mod: Path) -> None:
    lua.execute("attack.Lunerim = 100")
    assert _weapon(lua, mod)["power"] == {
        "TotalDamage": 130,
        "BaseDamage": 100,
        "ScalingDamage": 30,
    }


def test_catalog_keeps_a_weapon_when_the_game_will_not_give_its_power(
    lua: LuaRuntime, mod: Path
) -> None:
    lua.execute(
        'for _, data in ipairs(FindAllOf("BP_CharacterData_C")) do '
        "data.GetWeaponInstancePower = nil end"
    )
    assert "power" not in _weapon(lua, mod)


def _upgrades(lua: LuaRuntime, mod: Path, level: int) -> list[dict[str, object]]:
    lua.execute(f"levels.Lunerim = {level}")
    upgrades = _weapon(lua, mod)["upgrades"]
    assert isinstance(upgrades, list)
    return upgrades


@pytest.mark.parametrize(
    ("level", "first", "last"),
    [(4, 5, 20), (10, 11, 20), (15, 16, 25), (30, 31, 33)],
    ids=["up to 20", "ten ahead at least", "ten ahead", "no further than the top"],
)
def test_catalog_prices_a_weapons_coming_upgrades(
    lua: LuaRuntime, mod: Path, level: int, first: int, last: int
) -> None:
    levels = [upgrade["level"] for upgrade in _upgrades(lua, mod, level)]
    assert levels == list(range(first, last + 1))


def test_catalog_gives_a_weapon_at_the_top_no_upgrades(lua: LuaRuntime, mod: Path) -> None:
    assert _upgrades(lua, mod, 33) == []


def test_catalog_prices_each_upgrade_from_the_games_table(lua: LuaRuntime, mod: Path) -> None:
    assert _upgrades(lua, mod, 8)[:2] == [
        {"level": 9, "materials": {"UpgradeMaterial_Level2": 1}},
        {"level": 10, "materials": {"UpgradeMaterial_Level3": 2}},
    ]


def test_catalog_prices_only_the_next_upgrade_when_the_games_table_disagrees(
    lua: LuaRuntime, mod: Path
) -> None:
    lua.execute("next_cost = upgrade_material(2, 7)")
    assert _upgrades(lua, mod, 4) == [{"level": 5, "materials": {"UpgradeMaterial_Level2": 7}}]


def test_catalog_keeps_a_weapon_when_the_game_will_not_price_it(lua: LuaRuntime, mod: Path) -> None:
    lua.execute(
        'FindFirstOf("BP_jRPG_GI_Custom_C").InventorySystem.GetItemInstanceUpgradeCost = nil'
    )
    assert "upgrades" not in _weapon(lua, mod)


def _loadout(lua: LuaRuntime, mod: Path, character: str) -> object:
    loadouts = _export(lua, mod)["loadouts"]
    assert isinstance(loadouts, list)
    return next(entry["loadout"] for entry in loadouts if entry["character"] == character)


def test_catalog_gives_each_characters_loadout(lua: LuaRuntime, mod: Path) -> None:
    loadouts = _export(lua, mod)["loadouts"]
    assert isinstance(loadouts, list)
    assert sorted(entry["character"] for entry in loadouts) == ["Lune", "Sciel"]


def test_catalog_gives_a_loadout_as_a_build_file_holds_it(lua: LuaRuntime, mod: Path) -> None:
    assert _loadout(lua, mod, "Lune") == {
        "weapon": "Potierim",
        "pictos": ["AutoShell"],
        "luminas": ["OldLumina"],
        "skills": ["OldSkill"],
    }


def test_catalog_gives_a_loadouts_skills_in_slot_order(lua: LuaRuntime, mod: Path) -> None:
    lua.execute('slots = { [0] = "Tremor", [1] = "IceGust" }')
    loadout = _loadout(lua, mod, "Lune")
    assert isinstance(loadout, dict)
    assert loadout["skills"] == ["Tremor", "IceGust"]


def test_catalog_says_what_is_worn_only_in_the_loadouts(lua: LuaRuntime, mod: Path) -> None:
    catalog = _export(lua, mod)
    del catalog["loadouts"]
    text = json.dumps(catalog)
    assert not [word for word in ("wornBy", "equipped", "equippedLuminas") if f'"{word}"' in text]


def _validator() -> Draft7Validator:
    build, catalog = (
        json.loads((_ROOT / f"schema/{kind}.schema.json").read_text(encoding="utf-8"))
        for kind in ("build", "catalog")
    )
    # The catalog's loadouts are the build schema's, found beside it.
    registry = Registry[Schema]().with_resource("build.schema.json", Resource.from_contents(build))
    return Draft7Validator(catalog, registry=registry)


# Between them, these have the export write every field it has.
_EVERY_FIELD = """
for _, data in ipairs(FindAllOf("BP_CharacterData_C")) do
    if data.HardcodedNameID:ToString() == "Sciel" then data.HardcodedNameID = FName("Monoco") end
end
unlocked[2].BaseElementalType = 2
unlocked[2].TargetingType = 3
mechanic(unlocked[2], "StainsMechanic", { OverchargeRequiredStains = enum_map({ [2] = 2 }),
    ProducedStains = enum_map({ [3] = 1 }) })
mechanic(unlocked[2], "MaskMechanic",
    { AnyMaskInList = enum_array({ 3 }), AdvanceMeter = 4 }, "SkillComponents")
mechanic(unlocked[2], "ForetellMechanic", { RequiredForetellSumOnTargets = 1,
    RequiredForetellPerTarget = 2, RequiredForetellSumInBattle = 3,
    NoForetellOnTargets = true, ChargeType = 2 }, "single")
mechanic(unlocked[3], "PerfectionMechanic",
    { OverchargeMinimumRank = 3, OverchargeExactRank = 0 })
mechanic(unlocked[3], "StanceMechanic", { OverchargeStances = enum_array({ 2 }),
    CanSwitchToStances = enum_array({ 1 }) }, "SkillComponents")
mechanic(unlocked[3], "PerformBreakStun", {}, "single")
mechanic(unlocked[1], "PerfectionMechanic",
    { OverchargeMinimumRank = 0, OverchargeExactRank = 2 })
table.insert(tree_nodes, { "Stomp", 0, item = "Gold" })
elements.Lunerim = 2
scalings.Lunerim = { [1] = 4 }
item_stats.Lunerim = { [3] = 1200 }
item_stats.AutoShell = { [1] = 355 }
attack.Lunerim = 100
"""


def _keys(document: object) -> set[str]:
    if isinstance(document, dict):
        return set(document).union(*(_keys(value) for value in document.values()))
    if isinstance(document, list):
        return set().union(*(_keys(value) for value in document))
    return set()


def _declared(schema: object) -> set[str]:
    if isinstance(schema, dict):
        own = set(schema.get("properties", {}))
        return own.union(*(_declared(value) for value in schema.values()))
    if isinstance(schema, list):
        return set().union(*(_declared(value) for value in schema))
    return set()


@pytest.mark.parametrize(
    ("version", "ref"),
    [("1.4.0\n", "v1.4.0"), ("some-branch\n", "some-branch"), ("fix/the-thing\n", "fix/the-thing")],
    ids=["release", "branch", "branch with a slash"],
)
def test_the_export_points_at_the_schema_published_for_its_version(
    lua: LuaRuntime, mod: Path, version: str, ref: str
) -> None:
    (mod / "version.txt").write_text(version)
    assert _export(lua, mod)["$schema"] == (
        "https://raw.githubusercontent.com/frankiethekneeman/e33-build-manager/"
        f"{ref}/schema/catalog.schema.json"
    )


def test_the_export_points_at_the_newest_schema_without_a_version(
    lua: LuaRuntime, mod: Path
) -> None:
    (mod / "version.txt").unlink()
    assert "/main/schema/" in str(_export(lua, mod)["$schema"])


@pytest.mark.parametrize("made", ["", _EVERY_FIELD], ids=["plain", "every field"])
def test_the_export_matches_its_schema(lua: LuaRuntime, mod: Path, made: str) -> None:
    lua.execute(made)
    assert [error.message for error in _validator().iter_errors(_export(lua, mod))] == []


def test_the_catalog_schema_names_no_field_the_export_never_writes(
    lua: LuaRuntime, mod: Path
) -> None:
    lua.execute(_EVERY_FIELD)
    schema = json.loads((_ROOT / "schema/catalog.schema.json").read_text(encoding="utf-8"))
    assert _declared(schema) - _keys(_export(lua, mod)) == set()


def test_the_catalog_schema_refuses_a_field_it_does_not_name(lua: LuaRuntime, mod: Path) -> None:
    catalog = _export(lua, mod)
    pictos = catalog["pictos"]
    assert isinstance(pictos, list)
    pictos[0]["wornBy"] = "Lune"
    assert not _validator().is_valid(catalog)


def test_catalog_gives_each_holder_of_a_weapon_their_own_power(lua: LuaRuntime, mod: Path) -> None:
    lua.execute("attack.Scythe = 100")
    characters = _export(lua, mod)["characters"]
    powers = [
        _find(_find(characters, name)["weapons"], "Scythe")["power"] for name in ("Lune", "Sciel")
    ]
    assert [power["TotalDamage"] for power in powers if isinstance(power, dict)] == [130, 170]
