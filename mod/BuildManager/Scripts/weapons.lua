-- What the catalog says about a weapon beyond its level: its element, how it scales now, its
-- passives with the level that unlocks each, and its power in someone's hands. It only reads
-- the game.

local game = require("game")

local ELEMENT_OF = "BaseDamageType_31_00CBF5EC48FCC5F58D3E21BCCFF7CEAD"
-- The passive slots of a weapon, in the order they unlock.
local SLOTS = {
    "Level1Lumina_37_784B3E9C481C775586D1A89DCF6D6FD4",
    "Level2Lumina_38_82A460E444079A36F26DDCA706CF3CFA",
    "Level3Lumina_39_307DE22A4854A7781B622B91C882BC69",
    "Level4Lumina_40_0EB7E00747F0CED5D7259C995D5AB4A7",
}
local HELPERS = "/Game/Gameplay/Pictos/FL_ItemUpgradeHelpers.Default__FL_ItemUpgradeHelpers_C"
local ATTRIBUTE = "/Game/Gameplay/CharacterData/ECharacterAttribute.ECharacterAttribute"
local GRADE = "/Game/Gameplay/Pictos/Weapons/EAttributeScalingGrade.EAttributeScalingGrade"

-- Well past any weapon level, to bound the search for where each tier starts.
local LEVELS_SEARCHED = 99

local weapons = {}
-- The first level of each tier, once the game has been asked.
local tier_levels

---@param item Item a weapon
---@return table<string, string> scaling the grade of each attribute it scales with
local function read_scaling(item)
    local scaling = {}
    item.CurrentAttributeScaling:ForEach(function(key, value)
        local attribute = game.enum_name(ATTRIBUTE, game.unwrap(key) --[[@as integer]])
        local grade = game.enum_name(GRADE, game.unwrap(value) --[[@as integer]])
        if attribute and grade then
            scaling[attribute] = grade
        end
    end)
    return scaling
end

--- The game sorts weapon levels into quality tiers, so the first level of each is found by
--- asking it about one level after another.
---@param helpers UpgradeHelpers the game's upgrade helpers
---@param context Item any item: the game needs one to find the world it is in
---@return table<integer, integer> levels the first level of each tier
local function find_tier_levels(helpers, context)
    local first = {}
    for level = 1, LEVELS_SEARCHED do
        local out = {}
        helpers:GetWeaponQualityForUpgradeLevel(level, context, out)
        local tier = assert(game.unwrap(out.Quality), "no quality for level " .. level) --[[@as integer]]
        first[tier] = first[tier] or level
    end
    return first
end

--- The game gives each of a weapon's passives a tier.
---@param item Item a weapon
---@return table<string, integer> levels the level each passive unlocks at, by the passive's
--- name; empty, with a line in the log, when the game will not say
local function find_unlock_levels(item)
    local levels, given = {}, "nothing"
    --- Unchecked: which of the two is which, and their form, the engine does not promise.
    ---@param key any one of a passive's name and its tier
    ---@param value any the other
    local function note(key, value)
        key, value = game.unwrap(key), game.unwrap(value)
        -- Which of the two is the level is told by its type.
        if type(key) ~= "number" then
            key, value = value, key
        end
        levels[type(value) == "string" and value or value:ToString()] = tier_levels[key]
    end
    local read, problem = pcall(function()
        local helpers = game.find_object(HELPERS) --[[@as UpgradeHelpers]]
        tier_levels = tier_levels or find_tier_levels(helpers, item)
        local found = helpers:GetWeaponPassivesByUpgradeLevel(item.WeaponDefinition, item)
        given = type(found)
        if given == "userdata" then
            -- UE4SS names its own kinds, which says what to do next if this one fails.
            local named, kind = pcall(function()
                return found:type()
            end)
            given = named and tostring(kind) or given
        end
        if type(found) == "table" and not found.ForEach then
            for key, value in pairs(found) do
                note(key, value)
            end
        else
            found:ForEach(note)
        end
    end)
    if not read or not next(levels) then
        local why = read and "the game gave an empty " .. given or given .. ": " .. tostring(problem)
        game.log("no passive levels for " .. item.ItemDefinitionID:ToString() .. ": " .. why)
    end
    return levels
end

---@param item Item a weapon
---@return Passive[] passives in the order they unlock
local function list_passives(item)
    local levels = find_unlock_levels(item)
    local passives = {}
    for _, slot in ipairs(SLOTS) do
        local named = item.WeaponDefinition[slot] --[[@as FName]]
        local id = named:ToString()
        if id ~= "None" then
            local passive = game.describe_passive(id)
            -- The game names nearly every weapon passive "Weapon", so names are left out.
            passive.name, passive.id = nil, id
            passive.unlockLevel = levels[id]
            passives[#passives + 1] = passive
        end
    end
    return passives
end

--- The power the game shows for the weapon in this character's hands, with its parts: the
--- weapon's own, and what the character's attributes add by its scaling.
---@param data CharacterData
---@param item Item a weapon
---@return Amounts? power amounts under the game's names for them; nil, with a
--- line in the log, when the game will not say
function weapons.read_power(data, item)
    -- Each number comes back in a table of its own. The last is for a share by attribute.
    local total, base, scaling, shares = {}, {}, {}, {}
    local _, problem = pcall(function()
        data:GetWeaponInstancePower(item, total, base, scaling, shares)
    end)
    local power = {}
    for _, out in ipairs({ total, base, scaling }) do
        for name, value in pairs(out) do
            local amount = game.unwrap(value) --[[@as number]]
            if type(amount) == "number" and amount ~= 0 then
                power[name] = amount
            end
        end
    end
    if not next(power) then
        game.log(
            "no power for " .. item.ItemDefinitionID:ToString() .. ": " .. tostring(problem or "all zero")
        )
        return nil
    end
    return power
end

--- Adds what is true of the weapon whoever holds it.
---@param entry WeaponEntry the catalog's entry, which is changed
---@param item Item a weapon
---@return WeaponEntry entry the same one
function weapons.add_details(entry, item)
    entry.element = game.enum_name(game.ELEMENT, item.WeaponDefinition[ELEMENT_OF] --[[@as integer]])
    entry.stats = game.read_stats(item)
    entry.scaling = read_scaling(item)
    entry.passives = list_passives(item)
    return entry
end

return weapons
