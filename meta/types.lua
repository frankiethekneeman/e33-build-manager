---@meta
-- The shapes that more than one of the mod's files pass around. The game never loads this
-- file: it tells the language server what they hold. One used by a single file is declared
-- there, above what makes it.

--- The data object of one of the player's characters (BP_CharacterData_C). Only the game's
--- fields and functions that the mod uses are listed, here and on Item: add one as it is needed.
---@class CharacterData
---@field HardcodedNameID UObject internal name, such as "Lune"
---@field CharacterDefinition UObject what is fixed about them, such as their on-screen name
---@field CurrentLevel integer
---@field LuminaMaxPointsFromLevel integer
---@field LuminaMaxPointsFromConsumables integer
---@field EquipmentInstancePerSlot UObject map from gear slot to Item
---@field EquippedPassiveEffects UObject names of every passive in effect
---@field SkillGraph UObject their skill tree
---@field SkillGraphSystem UObject their skills: learned, equipped and points
---@field EquipItemInstanceInSlot fun(self: CharacterData, slot: table, item: Item)
---@field UnequipItemInstanceInSlot fun(self: CharacterData, slot: table)
---@field GetManuallyEquippedPassiveEffects fun(self: CharacterData, out: table)
---@field TryEquipLuminaPassive fun(self: CharacterData, name: any, out: table)
---@field UnequipLuminaPassive fun(self: CharacterData, name: any)
---@field GetWeaponInstancePower fun(self: CharacterData, item: Item, total: table, base: table, scaling: table, shares: table)

--- One owned weapon or Picto (BP_ItemInstance_Gear_C).
---@class Item
---@field ItemDefinitionID UObject the internal name that files use for it
---@field ItemStaticData UObject what every copy of it shares, such as its name and type
---@field CurrentLevel integer
---@field CurrentStats UObject map from stat to what it adds at this level
---@field CurrentAttributeScaling UObject weapons: map from attribute to grade
---@field WeaponDefinition UObject weapons: element and passives

--- What a character has on, as a build file gives it. All names are the game's internal ones.
---@class Loadout
---@field weapon string? without one, a character keeps the weapon they hold
---@field pictos string[] in slot order
---@field luminas string[] only those the player chose: a worn Picto's is not listed
---@field skills string[] in slot order; Gradient Attacks take no slot

--- A file that cannot be used, and why.
---@class Failure
---@field file string the file's name, without its folder
---@field problems string[] each a line to show the player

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
