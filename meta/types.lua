---@meta
-- The shapes that more than one of the mod's files pass around, with the catalog's entries
-- kept together among them. The game never loads this file: it tells the language server
-- what they hold.

--- What a character has on, as a build file gives it. All names are the game's internal ones.
---@class Loadout
---@field weapon string? without one, a character keeps the weapon they hold
---@field pictos string[] in slot order
---@field luminas string[] only those the player chose: a worn Picto's is not listed
---@field skills string[] in slot order; Gradient Attacks take no slot

--- Something a loadout puts on a character, by the game's internal name.
---@class Equippable
---@field type "weapon"|"picto"|"lumina"|"skill"
---@field id string

---@alias ProblemKind
---| "character_not_found"
---| "no_such_character"
---| "not_owned"
---| "not_wieldable"
---| "not_a_picto"
---| "listed_twice"
---| "too_many"
---| "worn"
---| "wanted_by_several"
---| "not_learned"
---| "gradient"
---| "picto_and_lumina"
---| "not_mastered"
---| "over_budget"
---| "no_build"
---| "several_builds"
---| "no_weapon"
---| "unnamed_build"
---| "unnamed_party"
---| "empty_party"
---| "name_taken"
---| "shared_name_taken"
---| "party_name_taken"
---| "unchecked" a check that could not run
---| "error" anything else, in the words it came with

--- Why something was refused. problems.describe words it; each kind has the fields it needs.
---@class Problem
---@field kind ProblemKind
---@field character string? whose loadout or build it is with, by internal name
---@field in_party boolean? one of several being dressed, so the words have to say whose
---@field equippable Equippable? the one the problem is about
---@field wearers string[]? who wears it, or all who want it
---@field list "pictos"|"skills"|nil the list with too many in it
---@field count integer? how many are listed, or what they cost
---@field limit integer? how many there is room for, or points to spend
---@field name string? a build's or party build's name
---@field message string? what an error said

--- A file that cannot be used, and why.
---@class Failure
---@field file string the file's name, without its folder
---@field problems Problem[] every reason
---@field party Party? the party build, if its file can still be read, so that it can be
--- edited

--- A pile of one thing in the inventory.
---@class Stack
---@field name string as the game shows it
---@field amount integer how many are held

--- A passive effect: what a Picto, Lumina or weapon does. Whoever lists one adds or drops
--- fields to suit.
---@class Passive
---@field name string?
---@field description string without styling, one effect to a line
---@field id string?
---@field cost integer? Lumina points
---@field unlockLevel integer? the weapon level that unlocks it

--- A build a character can use.
---@class Build
---@field name string
---@field path string the file's full path
---@field shared boolean whether it is in the Everyone folder
---@field cost integer the Lumina points it takes

-- What catalog.json lists, which schema/catalog.schema.json describes.

--- Numbers by name, such as a weapon's stats or the parts of its power.
---@alias Amounts table<string, number>

---@class ItemEntry
---@field id string
---@field name string
---@field level integer

---@class WeaponEntry: ItemEntry
---@field element string?
---@field power Amounts?
---@field stats Amounts?
---@field scaling table<string, string>? attribute to grade
---@field passives Passive[]?
---@field upgrades Upgrade[]?

---@class PictoEntry: ItemEntry
---@field cost integer?
---@field mastered boolean?
---@field stats Amounts?
---@field description string?

--- What a skill does with its owner's mechanic; which fields it has depends on the mechanic.
---@class MechanicEntry
---@field upgradeNeeds Amounts|table<string, string|integer|boolean>|nil
---@field produces Amounts?
---@field upgradedOn string[]?
---@field turns integer?
---@field charge string?
---@field upgradedIn string[]?
---@field switchesTo string[]?

---@class SkillEntry
---@field id string
---@field name string
---@field apCost integer
---@field element string?
---@field target string?
---@field description string
---@field stains MechanicEntry?
---@field wheel MechanicEntry?
---@field foretell MechanicEntry?
---@field rank MechanicEntry?
---@field stance MechanicEntry?
---@field breaks boolean?
---@field unlockCost integer?
---@field requiresItem string?
---@field linkedTo string[]?

---@class CharacterEntry
---@field id string
---@field name string
---@field level integer
---@field skillPoints integer?
---@field luminaPoints integer
---@field weapons WeaponEntry[]
---@field skills SkillEntry[]
---@field gradientAttacks SkillEntry[]
---@field unlearnedSkills SkillEntry[]
---@field maskWheel string[]?

---@class MaterialEntry
---@field id string
---@field name string
---@field tier integer
---@field count integer

---@class LoadoutEntry
---@field character string
---@field loadout Loadout

--- How many of each material an upgrade takes, by the material's internal name.
---@alias Materials table<string, integer>

--- One upgrade still to be bought.
---@class Upgrade
---@field level integer the level it reaches
---@field materials Materials
