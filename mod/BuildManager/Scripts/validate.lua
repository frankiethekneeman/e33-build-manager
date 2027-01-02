-- Every reason loadouts cannot be worn. An empty list means they can. It judges the loadouts
-- against the progress it is handed, and asks the game nothing.

local game = require("game")

local LIMITS = { pictos = 3, skills = 6 }
-- What one entry in each of a loadout's lists is.
local TYPES = { pictos = "picto", luminas = "lumina", skills = "skill" }

--- Each check takes what it needs of these, and reports what is wrong through `reject`.
---@param character string internal name
---@param loadout Loadout
---@param progress Progress
---@param reject Reject
local function check_lists(character, loadout, progress, reject)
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

---@param character string internal name
---@param loadout Loadout
---@param progress Progress
---@param reject Reject
local function check_weapon(character, loadout, progress, reject)
    if not loadout.weapon then
        return
    end
    local equippable = { type = "weapon", id = loadout.weapon }
    if not progress.item(loadout.weapon) then
        reject({ kind = "not_owned", equippable = equippable })
    elseif not progress.wields(character, loadout.weapon) then
        reject({ kind = "not_wieldable", equippable = equippable })
    end
end

---@param character string internal name
---@param loadout Loadout
---@param progress Progress
---@param reject Reject
local function check_pictos(character, loadout, progress, reject)
    for _, id in ipairs(loadout.pictos) do
        local held = progress.item(id)
        local equippable = { type = "picto", id = id }
        if not held then
            reject({ kind = "not_owned", equippable = equippable })
        elseif held ~= "picto" then
            reject({ kind = "not_a_picto", equippable = equippable })
        end
    end
end

---@param character string internal name
---@param loadout Loadout
---@param progress Progress
---@param reject Reject
local function check_skills(character, loadout, progress, reject)
    for _, name in ipairs(loadout.skills) do
        local learned = progress.skill(character, name)
        local equippable = { type = "skill", id = name }
        if not learned then
            reject({ kind = "not_learned", equippable = equippable })
        elseif learned == "gradient" then
            reject({ kind = "gradient", equippable = equippable })
        end
    end
end

---@param character string internal name
---@param loadout Loadout
---@param progress Progress
---@param reject Reject
local function check_luminas(character, loadout, progress, reject)
    local slotted = {}
    for _, id in ipairs(loadout.pictos) do
        slotted[id] = true
    end
    local total = 0
    for _, id in ipairs(loadout.luminas) do
        local equippable = { type = "lumina", id = id }
        if slotted[id] then
            reject({ kind = "picto_and_lumina", equippable = equippable })
        end
        local cost = progress.lumina_cost(id)
        if not cost then
            reject({ kind = "not_mastered", equippable = equippable })
        else
            total = total + cost
        end
    end
    local budget = progress.lumina_points(character)
    if total > budget then
        reject({ kind = "over_budget", count = total, limit = budget })
    end
end

local CHECKS = { check_lists, check_weapon, check_pictos, check_skills, check_luminas }

--- Adds a problem with the loadout being checked.
---@alias Reject fun(problem: Problem)

local validate = {}

---@param found Problem[] added to
---@param more Problem[]
local function append(found, more)
    for _, problem in ipairs(more) do
        found[#found + 1] = problem
    end
end

--- Every reason the character could not wear the loadout, were there nobody else.
---@param character string internal name
---@param loadout Loadout
---@param progress Progress
---@return Problem[] problems
function validate.loadout(character, loadout, progress)
    local found = {}
    ---@param problem Problem
    local function reject(problem)
        problem.character = character
        found[#found + 1] = problem
    end
    if not progress.has_character(character) then
        reject({ kind = "character_not_found" })
        return found
    end
    for _, check in ipairs(CHECKS) do
        -- A check that cannot run counts against the loadout.
        local ran, problem = pcall(check, character, loadout, progress, reject)
        if not ran then
            reject({ kind = "unchecked", message = game.reason(problem) })
        end
    end
    return found
end

--- A Picto has one wearer.
---@param characters LoadoutEntry[]
---@return Problem[] problems one for each Picto held by more than one, naming all of them
function validate.pictos(characters)
    local pictos, holders = {}, {}
    for _, entry in ipairs(characters) do
        local counted = {}
        for _, id in ipairs(entry.loadout.pictos) do
            -- One listed twice is still held by one.
            if not counted[id] then
                counted[id] = true
                if not holders[id] then
                    holders[id] = {}
                    pictos[#pictos + 1] = id
                end
                table.insert(holders[id], entry.character)
            end
        end
    end
    local found = {}
    for _, id in ipairs(pictos) do
        if #holders[id] > 1 then
            local equippable = { type = "picto", id = id }
            found[#found + 1] = { kind = "wanted_by_several", equippable = equippable, wearers = holders[id] }
        end
    end
    return found
end

--- Every reason these characters cannot all be wearing these loadouts.
---@param characters LoadoutEntry[]
---@param progress Progress
---@return Problem[] problems
function validate.characters(characters, progress)
    local found = {}
    for _, entry in ipairs(characters) do
        append(found, validate.loadout(entry.character, entry.loadout, progress))
    end
    append(found, validate.pictos(characters))
    return found
end

return validate
