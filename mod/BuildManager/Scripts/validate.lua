-- validate(character, loadout, freed) lists every reason the loadout cannot be applied.
-- `freed` names characters whose Pictos will come off first, so theirs may be taken.
-- An empty list means it can. It only reads the game.

local game = require("game")
local names = require("names")

local LIMITS = { pictos = 3, skills = 6 }
-- Pictos are the game's own term, which it capitalises.
local PLURALS = { pictos = "Pictos", skills = "skills" }

-- How a message names what each of a loadout's lists holds.
local NAMERS = { pictos = names.item, luminas = names.passive, skills = names.skill }

--- Each check takes what it needs of these, and reports what is wrong through `reject`.
---@param data CharacterData
---@param loadout Loadout
---@param reject Reject
local function check_lists(data, loadout, reject)
    for _, key in ipairs({ "pictos", "luminas", "skills" }) do
        local seen = {}
        for _, name in ipairs(loadout[key]) do
            if seen[name] then
                reject("%s is listed twice in %s", NAMERS[key](name, data), key)
            end
            seen[name] = true
        end
        if LIMITS[key] and #loadout[key] > LIMITS[key] then
            reject("There are %d %s and room for %d", #loadout[key], PLURALS[key], LIMITS[key])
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
    if not item then
        reject("Weapon %s is not owned", names.item(loadout.weapon))
        return
    end
    if not game.can_wield(data, item) then
        reject("%s is not a weapon this character can use", names.item(loadout.weapon))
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
        if not item then
            reject("Picto %s is not owned", names.item(id))
        elseif not game.is_picto(item) then
            reject("%s is not a Picto", names.item(id))
        end
        for _, other in ipairs(game.list_characters()) do
            local wearer = other.HardcodedNameID:ToString()
            if wearer ~= own_name and not freed[wearer] then
                for _, gear in ipairs(game.list_gear(other)) do
                    if gear.id == id then
                        reject("Picto %s is worn by %s", names.item(id), names.character(wearer))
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
        if not skill then
            reject("Skill %s is not learned", names.skill(name, data))
        elseif skill.SkillType == game.GRADIENT then
            reject("%s is a Gradient Attack and takes no skill slot", names.skill(name, data))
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
        if slotted[id] then
            reject("%s is both a Picto and a Lumina", names.passive(id))
        end
        if not mastered[id] then
            reject("Picto %s is not mastered, so it is not available as a Lumina", names.passive(id))
        else
            total = total + game.lumina_cost(id)
        end
    end
    local budget = game.lumina_points(data)
    if total > budget then
        reject("The Luminas cost %d and there are %d points", total, budget)
    end
end

local CHECKS = { check_lists, check_weapon, check_pictos, check_skills, check_luminas }

--- Adds a problem, formatted as string.format would.
---@alias Reject fun(form: string, ...: string|integer)

--- Every reason the loadout cannot be applied. It only reads the game.
---@param character string internal name
---@param loadout Loadout
---@param freed table<string, true>? characters whose Pictos will come off first, so theirs
--- may be taken
---@return string[] problems empty if it can be applied
return function(character, loadout, freed)
    local problems = {}
    ---@param form string as string.format takes it
    ---@param ... string|integer what goes into it
    local function reject(form, ...)
        problems[#problems + 1] = form:format(...)
    end
    local data = game.find_character(character)
    if not data then
        return { character .. " was not found" }
    end
    for _, check in ipairs(CHECKS) do
        -- A check that cannot run counts against the loadout.
        local ran, problem = pcall(check, data, loadout, reject, freed or {})
        if not ran then
            reject("Could not check: %s", game.reason(problem))
        end
    end
    return problems
end
