-- apply(character, loadout) puts a character into a loadout that validate has passed:
--   { weapon = "...", pictos = {...}, luminas = {...}, skills = {...} }
-- using the game's internal names. Without a weapon, the one held is kept.

local game = require("game")

local function list_passives(data)
    local names = {}
    data.EquippedPassiveEffects:ForEach(function(_, element)
        names[#names + 1] = game.unwrap(element):ToString()
    end)
    return names
end

-- Find everything before changing anything, so a missing part leaves the character alone.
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

-- With all gear off, whatever passives remain are Luminas. Gear brings its own back.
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

-- The game only takes a weapon into an empty slot.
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

local function find_weapon(data)
    for _, gear in ipairs(game.list_gear(data)) do
        if gear.kind == game.WEAPON then
            return gear.item
        end
    end
end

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

return function(character, loadout)
    change(loadout, resolve(character, loadout))
end
