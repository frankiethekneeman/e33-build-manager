---@meta
-- The shapes that more than one of the mod's files pass around. The game never loads this
-- file: it tells the language server what they hold. One used by a single file is declared
-- there, above what makes it.

--- The data object of one of the player's characters (BP_CharacterData_C): their level,
--- attributes, gear and skills.
---@alias CharacterData UObject

--- One owned weapon or Picto (BP_ItemInstance_Gear_C), with its own level. Its
--- ItemDefinitionID is the internal name that files use for it.
---@alias Item UObject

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
