-- Lookups into the running game, shared by validate and apply.

local game = {}

local TAG = "[BuildManager] "
-- The game's structs carry these generated suffixes on their field names.
game.SLOT_TYPE = "ItemType_4_419B69C74E6D605B52FA82A76F128C96"
game.SLOT_INDEX = "SlotIndex_7_4AC21CC043F87846335A25B9212005AB"
local LUMINA_COST = "LuminaCost_15_BC10A93D48987A14F96279AC521E94CF"
local LUMINA_NAME = "Name_2_10859E81431F2583F434998C9A00D4AC"
local PASSIVE_TEXT = "Description_12_EEFC7EED42F5C4FA14BBD7B356617893"
local IS_LEARNT = "IsLearnt_9_2561000E49D90653437DE9A45BE2A86D"
local ITEM_TYPE = "Item_Type_88_2F24F8FB4235429B4DE1399DBA533C78"
local ITEM_SUBTYPE = "Item_Subtype_87_0CE0028F4D632385B61EDABBFBDF5360"
local ALLOWED_SUBTYPES = "AllowedEquipmentSubtypes_30_BFAD31F7402E66AC596911BFA36BF9AF"
-- Where an item's and a character's on-screen names are kept.
game.ITEM_NAME = "Item_DisplayName_89_41C0C54E4A55598869C84CA3B5B5DECA"
game.CHARACTER_NAME = "CharacterDisplayName_35_7144B79845CDB4D462F0C786FF9C9111"
local PARTY_MEMBER = "CharacterHardcodedName_2_2A63D4C5433428900D69748563F50580"
local STACK_AMOUNT = "StacksAmount_2_9F82380C4167D3E4C37234817EF904DC"
local STACK_ITEM = "ItemStaticData_9_59CF465348F5D7696BDFE68CB4071486"
local ITEM_ID = "Item_HardcodedName_90_C7F763B74AAB28EF890A66854D7D95AA"
local PASSIVES_TABLE = "/Game/Gameplay/Lumina/DT_PassiveEffects.DT_PassiveEffects"
-- E_jRPG_ItemType in the running game, which numbers these differently from the save.
game.WEAPON = 1
game.PICTO = 2
-- ESkillType of a Gradient Attack, which takes no skill slot.
game.GRADIENT = 2
-- Where the game keeps the enumeration of elements, which skills and weapons both use.
game.ELEMENT = "/Game/Gameplay/ElementalTypes/EAttackType.EAttackType"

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

--- One thing a character has equipped.
---@class GearPiece
---@field kind integer E_jRPG_ItemType, such as game.WEAPON or game.PICTO
---@field index integer which slot of that kind, counted from 0
---@field id string the item's internal name
---@field item Item

--- A character the player has.
---@class Member
---@field id string internal name, such as "Lune"
---@field data CharacterData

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

--- An error's message, without where in our code it arose.
---@param problem any what pcall gave when it failed
---@return string
function game.reason(problem)
    return (tostring(problem):gsub("^.-%.lua:%d+: ", ""))
end

--- Logs why a file cannot be used.
---@param path string the file's full path
---@param problems string[] every reason
---@return Failure
function game.reject(path, problems)
    local file = path:match("[^\\/]+$")
    for _, problem in ipairs(problems) do
        game.log("rejected " .. file .. ": " .. problem)
    end
    return { file = file, problems = problems }
end

--- A gear slot, as the game's functions take it.
---@param kind integer game.WEAPON or game.PICTO
---@param index integer which slot of that kind, counted from 0
---@return table
function game.slot(kind, index)
    return { [game.SLOT_TYPE] = kind, [game.SLOT_INDEX] = index }
end

--- Writes a line to UE4SS.log, marked as ours.
---@param line string
function game.log(line)
    print(TAG .. line .. "\n")
end

--- The name the game shows for a value of one of its enumerations.
---@param path string where the game keeps the enumeration
---@param value integer the value, as an object holds it
---@return string? name nil for a value the game calls invalid; the number as text, with a
--- line in the log, when the game will not say
function game.enum_name(path, value)
    local read, name = pcall(function()
        local enum = StaticFindObject(path)
        assert(enum:IsValid(), "not found")
        local reader = StaticFindObject("/Script/Engine.Default__KismetNodeHelperLibrary")
        return reader:GetEnumeratorUserFriendlyName(enum, value):ToString()
    end)
    if not read or name == "" then
        game.log(string.format("no name for %d of %s: %s", value, path, name))
        return tostring(value)
    end
    if name ~= "Invalid" then
        return name
    end
end

--- UE4SS wraps what a container holds; values without a wrapper pass through.
---@param value any
---@return any
function game.unwrap(value)
    local wrapped, inner = pcall(function()
        return value:get()
    end)
    if wrapped then
        return inner
    end
    return value
end

---@param id string a passive's internal name, which its Picto and Lumina share
---@return table row its row of the game's table
local function find_passive(id)
    return StaticFindObject(PASSIVES_TABLE):FindRow(id)
end

---@param id string a passive's internal name
---@return integer points what it takes to equip as a Lumina
function game.lumina_cost(id)
    return find_passive(id)[LUMINA_COST]
end

---@param id string a passive's internal name
---@return string name as the game shows it
function game.lumina_name(id)
    return find_passive(id)[LUMINA_NAME]:ToString()
end

local STAT = "/Game/jRPGTemplate/Enumerations/E_jRPG_StatType.E_jRPG_StatType"

--- What a weapon or Picto adds while worn, as the game has worked it out for its level.
---@param item Item
---@return table<string, number> stats amounts by the stat's name; zeroes are left out
function game.read_stats(item)
    local stats = {}
    item.CurrentStats:ForEach(function(key, value)
        local stat, amount = game.enum_name(STAT, game.unwrap(key)), game.unwrap(value)
        if stat and amount ~= 0 then
            stats[stat] = amount
        end
    end)
    return stats
end

--- The game's text without its styling. An icon stands for a word, so its name stays, in
--- brackets to keep a run of them apart. Each line is an effect of its own, so the lines stay.
---@param text string as the game holds it, with markup
---@return string
function game.plain_text(text)
    local bare = text:gsub('<img id="([^"]*)"%s*/>', "[%1]")
        :gsub("<[^>]*>", "")
        :gsub("[ \t\r]+", " ")
        :gsub(" ?\n ?", "\n")
    return (bare:match("^%s*(.-)%s*$"))
end

---@param id string a passive's internal name
---@return Passive passive its name and what it does
function game.describe_passive(id)
    local passive = find_passive(id)
    return {
        name = passive[LUMINA_NAME]:ToString(),
        description = game.plain_text(passive[PASSIVE_TEXT]:ToString()),
    }
end

--- One of the game's objects by its path, loading it if nothing else has yet. It is an error
--- for there to be none.
---@param path string
---@return UObject
function game.find_object(path)
    local found = StaticFindObject(path)
    if not found:IsValid() then
        LoadAsset(path)
        found = StaticFindObject(path)
    end
    assert(found:IsValid(), path .. " was not found")
    return found
end

--- The points the character has in all for Luminas, spent or not.
---@param data CharacterData
---@return integer
function game.lumina_points(data)
    return data.LuminaMaxPointsFromLevel + data.LuminaMaxPointsFromConsumables
end

--- Where the game keeps what the whole party shares.
---@return UObject
local function find_instance()
    return FindFirstOf("BP_jRPG_GI_Custom_C")
end

--- What upgrades weapons, and knows what that takes.
---@return UObject
function game.find_upgrade_system()
    return find_instance().InventorySystem
end

--- The mastered Pictos, whose effects can be worn as Luminas. Mastery is shared by the whole
--- party.
---@return table<string, true> mastered keyed by the passive's internal name
function game.collect_mastered()
    local mastered = {}
    find_instance().SharedPassiveEffectProgression:ForEach(function(key, value)
        if game.unwrap(value)[IS_LEARNT] then
            mastered[game.unwrap(key):ToString()] = true
        end
    end)
    return mastered
end

--- Every character data object the game has. A character may appear more than once: see
--- game.list_roster.
---@return CharacterData[]
function game.list_characters()
    return FindAllOf("BP_CharacterData_C") or {}
end

--- Those in the party now.
---@return string[] names internal names, in party order
function game.list_party()
    local party = {}
    find_instance().CurrentParty:ForEach(function(_, element)
        party[#party + 1] = game.unwrap(element)[PARTY_MEMBER]:ToString()
    end)
    return party
end

--- What is carried by the stack, such as materials.
---@return table<string, Stack> stacks keyed by the thing's internal name
function game.collect_stacks()
    local stacks = {}
    find_instance().Inventory:ForEach(function(_, element)
        local stack = game.unwrap(element)
        local item = stack[STACK_ITEM]
        stacks[item[ITEM_ID]:ToString()] = {
            name = item[game.ITEM_NAME]:ToString(),
            amount = stack[STACK_AMOUNT],
        }
    end)
    return stacks
end

--- Unspent skill points. The character's own counts of them stay empty, as its skill lists do.
---@param data CharacterData
---@return integer
function game.skill_points(data)
    local system = game.find_skill_system(data)
    return system.SkillPointsFromLeveling + system.SkillPointsFromItems - system.CurrentlyUsedSkillPoints
end

--- Each character the player has, once.
---@return Member[]
function game.list_roster()
    local members, seen = {}, {}
    for _, data in ipairs(game.list_characters()) do
        local id = data.HardcodedNameID:ToString()
        if not seen[id] then
            members[#members + 1] = { id = id, data = data }
            seen[id] = true
        end
    end
    return members
end

---@param name string internal name, such as "Maelle"
---@return CharacterData? data nil if the player has no such character
function game.find_character(name)
    for _, data in ipairs(game.list_characters()) do
        if data.HardcodedNameID:ToString() == name then
            return data
        end
    end
end

--- Everything the character has equipped, in no particular order.
---@param data CharacterData
---@return GearPiece[]
function game.list_gear(data)
    local gear = {}
    data.EquipmentInstancePerSlot:ForEach(function(key, value)
        local slot = game.unwrap(key)
        local item = game.unwrap(value)
        gear[#gear + 1] = {
            kind = slot[game.SLOT_TYPE],
            index = slot[game.SLOT_INDEX],
            id = item.ItemDefinitionID:ToString(),
            item = item,
        }
    end)
    return gear
end

--- Every owned weapon and Picto object, copies included.
---@return Item[]
local function list_instances()
    return FindAllOf("BP_ItemInstance_Gear_C") or {}
end

--- The owned weapons and Pictos, one of each name.
---@return Item[]
function game.list_items()
    local items, seen = {}, {}
    for _, item in ipairs(list_instances()) do
        local id = item.ItemDefinitionID:ToString()
        if not seen[id] then
            items[#items + 1] = item
            seen[id] = true
        end
    end
    return items
end

---@param item Item
---@return boolean
function game.is_picto(item)
    return item.ItemStaticData[ITEM_TYPE] == game.PICTO
end

---@param item Item
---@return boolean
function game.is_weapon(item)
    return item.ItemStaticData[ITEM_TYPE] == game.WEAPON
end

--- The game would put any weapon in any hand, so the kind is checked here.
---@param data CharacterData
---@param item Item
---@return boolean fits false for anything that is not a weapon
function game.can_wield(data, item)
    local subtype = item.ItemStaticData[ITEM_SUBTYPE]
    local fits = false
    data.CharacterDefinition[ALLOWED_SUBTYPES]:ForEach(function(element)
        fits = fits or game.unwrap(element) == subtype
    end)
    return fits and game.is_weapon(item)
end

---@param id string a weapon's or Picto's internal name
---@return Item? item nil if it is not owned
function game.find_item(id)
    for _, item in ipairs(list_instances()) do
        if item.ItemDefinitionID:ToString() == id then
            return item
        end
    end
end

--- Skills live on the character's skill system; the lists on the character itself are empty.
---@param data CharacterData
---@return UObject system it is an error for there to be none
function game.find_skill_system(data)
    local system = data.SkillGraphSystem
    assert(system:IsValid(), "skill system was not found")
    return system
end

--- The Luminas the player has put on the character.
---@param data CharacterData
---@param gear GearPiece[] the character's gear, from game.list_gear
---@return string[] names
local function list_chosen_luminas(data, gear)
    local worn = {}
    for _, piece in ipairs(gear) do
        if piece.kind == game.PICTO then
            worn[piece.id] = true
        end
    end
    local chosen, names = {}, {}
    data:GetManuallyEquippedPassiveEffects(chosen)
    for _, element in ipairs(chosen) do
        local id = game.unwrap(element):ToString()
        -- A Lumina also worn as a Picto is only the Picto.
        if not worn[id] then
            names[#names + 1] = id
        end
    end
    return names
end

---@param data CharacterData
---@return string[] names of the skills in the character's slots, in slot order
local function list_equipped_skills(data)
    local names = {}
    game.find_skill_system(data).EquippedSkills:ForEach(function(_, element)
        local skill = game.unwrap(element)
        if skill:IsValid() then
            names[#names + 1] = skill.NameID:ToString()
        end
    end)
    return names
end

--- What the character has on now.
---@param data CharacterData
---@return Loadout
function game.read_loadout(data)
    local weapon, worn = nil, {}
    local equipment = game.list_gear(data)
    for _, gear in ipairs(equipment) do
        if gear.kind == game.WEAPON then
            weapon = gear.id
        elseif gear.kind == game.PICTO then
            worn[#worn + 1] = gear
        end
    end
    table.sort(worn, function(a, b)
        return a.index < b.index
    end)
    local loadout = { weapon = weapon, pictos = {} }
    for position, gear in ipairs(worn) do
        loadout.pictos[position] = gear.id
    end
    loadout.luminas = list_chosen_luminas(data, equipment)
    loadout.skills = list_equipped_skills(data)
    return loadout
end

--- The skills the character has learned.
---@param system UObject from game.find_skill_system
---@return table<string, UObject> skills keyed by internal name in lower case
function game.collect_skills(system)
    local skills = {}
    system.UnlockedSkills:ForEach(function(_, element)
        local skill = game.unwrap(element)
        skills[skill.NameID:ToString():lower()] = skill
    end)
    return skills
end

--- The character page on screen, if one is open.
---@return UObject? page
---@return CharacterData? shown whose page it is
function game.find_open_page()
    for _, menu in ipairs(FindAllOf("WBP_GM_CharacterMenuContainer_C") or {}) do
        if menu:IsActivated() then
            local page = menu.CurrentActiveWidget
            if not page:IsValid() then
                page = menu.WBP_GM_CharacterOverview
            end
            local shown = page.CurrentCharacterData
            if shown:IsValid() then
                return page, shown
            end
        end
    end
end

--- Whether the menus are being steered with keys or a controller rather than the mouse.
---@param widget UObject any widget on screen
---@return boolean
function game.is_navigating(widget)
    local helpers = StaticFindObject("/Script/SandFall.Default__InputBlueprintHelpers")
    return helpers:IsInGamepadOrKeyboardNavigationMode(widget)
end

--- The party overview, if it is the screen being looked at.
---@return UObject?
function game.find_party_page()
    for _, page in ipairs(FindAllOf("WBP_GM_TeamOverview3D_Page_C") or {}) do
        if page:IsActivated() then
            return page
        end
    end
end

-- ECommonInputType
local GAMEPAD = 1

---@return boolean on whether the game's latest input came from a controller
function game.on_controller()
    return FindFirstOf("CommonInputSubsystem"):GetCurrentInputType() == GAMEPAD
end

return game
