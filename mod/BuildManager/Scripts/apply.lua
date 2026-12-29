-- apply(character, loadout) puts a character into a loadout that validate has passed:
--   { weapon = "...", pictos = {...}, luminas = {...}, skills = {...} }
-- using the game's internal names. Without a weapon, the one held is kept.

local game = require("game")

---@param data CharacterData
---@return string[] names of every passive in effect, from gear and Luminas alike
local function list_passives(data)
    local names = {}
    data.EquippedPassiveEffects:ForEach(function(_, element)
        local name = game.unwrap(element) --[[@as FName]]
        names[#names + 1] = name:ToString()
    end)
    return names
end

--- A loadout's names turned into the game's objects.
---@class Plan
---@field data CharacterData
---@field system SkillSystem
---@field unlocked table<string, Skill> learned skills, by name in lower case
---@field weapon Item? nil to keep the one held
---@field pictos Item[] in slot order
---@field skills Skill[] in slot order

--- Finds everything before anything is changed, so a missing part leaves the character alone.
---@param character string internal name
---@param loadout Loadout
---@return Plan plan it is an error for any part to be missing
local function resolve(character, loadout)
    local data = assert(game.find_character(character), character .. " was not found")
    local system = game.find_skill_system(data)
    local unlocked = game.collect_skills(system)
    local plan = { data = data, system = system, unlocked = unlocked, pictos = {}, skills = {} }
    for _, name in ipairs(loadout.skills) do
        plan.skills[#plan.skills + 1] = assert(unlocked[name:lower()], name .. " is not learned")
    end
    if loadout.weapon then
        plan.weapon = assert(game.find_item(loadout.weapon), loadout.weapon .. " is not owned")
    end
    for _, id in ipairs(loadout.pictos) do
        plan.pictos[#plan.pictos + 1] = assert(game.find_item(id), id .. " is not owned")
    end
    return plan
end

--- Takes off the weapon, Pictos and Luminas. With all gear off, whatever passives remain are
--- Luminas; gear brings its own back.
---@param data CharacterData
local function strip(data)
    for _, gear in ipairs(game.list_gear(data)) do
        if gear.kind == game.WEAPON or gear.kind == game.PICTO then
            data:UnequipItemInstanceInSlot(game.slot(gear.kind, gear.index))
        end
    end
    for _, name in ipairs(list_passives(data)) do
        data:UnequipLuminaPassive(FName(name))
    end
end

--- The game only takes a weapon into an empty slot. It is an error if it refuses this one,
--- and `old` goes back.
---@param data CharacterData
---@param item Item the weapon to hold
---@param old Item? the weapon held before
local function equip_weapon(data, item, old)
    local id = item.ItemDefinitionID:ToString()
    data:EquipItemInstanceInSlot(game.slot(game.WEAPON, 0), item)
    for _, gear in ipairs(game.list_gear(data)) do
        if gear.kind == game.WEAPON and gear.id == id then
            return
        end
    end
    -- Never leave the character empty-handed.
    if old then
        data:EquipItemInstanceInSlot(game.slot(game.WEAPON, 0), old)
    end
    error("the game refused " .. id)
end

---@param data CharacterData
---@return Item? weapon the one in hand
local function find_weapon(data)
    for _, gear in ipairs(game.list_gear(data)) do
        if gear.kind == game.WEAPON then
            return gear.item
        end
    end
end

---@param loadout Loadout
---@param plan Plan what resolve found for it
local function change(loadout, plan)
    local data = plan.data
    local old = find_weapon(data)
    -- A weapon that is kept comes off too, so that all which is left are Luminas.
    local weapon = plan.weapon or old
    strip(data)
    if weapon then
        equip_weapon(data, weapon, old)
    end
    for position, item in ipairs(plan.pictos) do
        data:EquipItemInstanceInSlot(game.slot(game.PICTO, position - 1), item)
    end
    for _, name in ipairs(loadout.luminas) do
        data:TryEquipLuminaPassive(FName(name), {})
    end
    for _, skill in pairs(plan.unlocked) do
        plan.system:UnequipSkill(skill)
    end
    -- Removing a skill leaves its slot behind, so each one is placed by number.
    for position, skill in ipairs(plan.skills) do
        plan.system:EquipSkillAtSlot(skill, position - 1)
    end
end

--- Puts a character into a loadout.
---@param character string internal name
---@param loadout Loadout one that validate has passed
return function(character, loadout)
    change(loadout, resolve(character, loadout))
end
