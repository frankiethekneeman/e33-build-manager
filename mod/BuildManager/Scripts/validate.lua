-- validate(character, loadout, freed) lists every reason the loadout cannot be applied.
-- `freed` names characters whose Pictos will come off first, so theirs may be taken.
-- An empty list means it can. It only reads the game.

local game = require("game")

local LIMITS = { pictos = 3, skills = 6 }
-- What one entry in each of a loadout's lists is.
local TYPES = { pictos = "picto", luminas = "lumina", skills = "skill" }

--- Each check takes what it needs of these, and reports what is wrong through `reject`.
---@param data CharacterData
---@param loadout Loadout
---@param reject Reject
local function check_lists(data, loadout, reject)
    for _, key in ipairs({ "pictos", "luminas", "skills" }) do
        local seen = {}
        for _, name in ipairs(loadout[key]) do
            if seen[name] then
                reject({ kind = "listed_twice", equippable = { type = TYPES[key], id = name } })
            end
            seen[name] = true
        end
        if LIMITS[key] and #loadout[key] > LIMITS[key] then
            reject({ kind = "too_many", list = key, count = #loadout[key], limit = LIMITS[key] })
        end
    end
end

---@param data CharacterData
---@param loadout Loadout
---@param reject Reject
local function check_weapon(data, loadout, reject)
    if not loadout.weapon then
        return
    end
    local item = game.find_item(loadout.weapon)
    local equippable = { type = "weapon", id = loadout.weapon }
    if not item then
        reject({ kind = "not_owned", equippable = equippable })
        return
    end
    if not game.can_wield(data, item) then
        reject({ kind = "not_wieldable", equippable = equippable })
    end
end

--- A Picto has one wearer, so never take one from somebody else unasked.
---@param data CharacterData
---@param loadout Loadout
---@param reject Reject
---@param freed table<string, true> characters whose Pictos will come off first
local function check_pictos(data, loadout, reject, freed)
    local own_name = data.HardcodedNameID:ToString()
    for _, id in ipairs(loadout.pictos) do
        local item = game.find_item(id)
        local equippable = { type = "picto", id = id }
        if not item then
            reject({ kind = "not_owned", equippable = equippable })
        elseif not game.is_picto(item) then
            reject({ kind = "not_a_picto", equippable = equippable })
        end
        for _, other in ipairs(game.list_characters()) do
            local wearer = other.HardcodedNameID:ToString()
            if wearer ~= own_name and not freed[wearer] then
                for _, gear in ipairs(game.list_gear(other)) do
                    if gear.id == id then
                        reject({ kind = "worn", equippable = equippable, wearers = { wearer } })
                    end
                end
            end
        end
    end
end

---@param data CharacterData
---@param loadout Loadout
---@param reject Reject
local function check_skills(data, loadout, reject)
    local unlocked = game.collect_skills(game.find_skill_system(data))
    for _, name in ipairs(loadout.skills) do
        local skill = unlocked[name:lower()]
        local equippable = { type = "skill", id = name }
        if not skill then
            reject({ kind = "not_learned", equippable = equippable })
        elseif skill.SkillType == game.GRADIENT then
            reject({ kind = "gradient", equippable = equippable })
        end
    end
end

---@param data CharacterData
---@param loadout Loadout
---@param reject Reject
local function check_luminas(data, loadout, reject)
    local slotted = {}
    for _, id in ipairs(loadout.pictos) do
        slotted[id] = true
    end
    local mastered = game.collect_mastered()
    local total = 0
    for _, id in ipairs(loadout.luminas) do
        local equippable = { type = "lumina", id = id }
        if slotted[id] then
            reject({ kind = "picto_and_lumina", equippable = equippable })
        end
        if not mastered[id] then
            reject({ kind = "not_mastered", equippable = equippable })
        else
            total = total + game.lumina_cost(id)
        end
    end
    local budget = game.lumina_points(data)
    if total > budget then
        reject({ kind = "over_budget", count = total, limit = budget })
    end
end

local CHECKS = { check_lists, check_weapon, check_pictos, check_skills, check_luminas }

--- Adds a problem with the loadout being checked.
---@alias Reject fun(problem: Problem)

--- Every reason the loadout cannot be applied. It only reads the game.
---@param character string internal name
---@param loadout Loadout
---@param freed table<string, true>? characters whose Pictos will come off first, so theirs
--- may be taken
---@return Problem[] problems empty if it can be applied
return function(character, loadout, freed)
    local found = {}
    ---@param problem Problem
    local function reject(problem)
        problem.character = character
        found[#found + 1] = problem
    end
    local data = game.find_character(character)
    if not data then
        reject({ kind = "character_not_found" })
        return found
    end
    for _, check in ipairs(CHECKS) do
        -- A check that cannot run counts against the loadout.
        local ran, problem = pcall(check, data, loadout, reject, freed or {})
        if not ran then
            reject({ kind = "unchecked", message = game.reason(problem) })
        end
    end
    return found
end
