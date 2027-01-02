-- What the player has got so far, which loadouts are judged against: who they have, what they
-- hold, have learned and have mastered. validate is handed it and asks the game nothing.

local game = require("game")

local progress = {}

--- Each thing is read from the game the first time it is asked about and answered from then
--- on, so one of these is only good for as long as nothing changes.
---@class Progress
---@field has_character fun(character: string): boolean
---@field item fun(id: string): ("picto"|"other")? what is held under the name
---@field wields fun(character: string, id: string): boolean whether the item held under the
--- name is a weapon the character can use
---@field skill fun(character: string, name: string): ("skill"|"gradient")? what the character
--- has learned by the name
---@field lumina_cost fun(passive: string): integer? nil unless the passive is mastered
---@field lumina_points fun(character: string): integer how many the character has to spend

--- A function worked out once for each thing it is asked about.
---@generic T
---@param work fun(key: string): T
---@return fun(key: string): T
local function once(work)
    local known = {}
    return function(key)
        if known[key] == nil then
            known[key] = work(key)
        end
        return known[key]
    end
end

---@return Progress
function progress.read()
    local character = once(game.find_character)
    local item = once(game.find_item)
    ---@param name string
    ---@return CharacterData data it is an error for there to be no such character
    local function data(name)
        return assert(character(name), name .. " is not a character")
    end
    local skills = once(function(name)
        return game.collect_skills(game.find_skill_system(data(name)))
    end)
    local price = once(game.lumina_cost)
    local mastered
    return {
        has_character = function(name)
            return character(name) ~= nil
        end,
        item = function(id)
            local held = item(id)
            if held then
                return game.is_picto(held) and "picto" or "other"
            end
        end,
        wields = function(name, id)
            return game.can_wield(data(name), assert(item(id), id .. " is not held"))
        end,
        skill = function(name, skill)
            local learned = skills(name)[skill:lower()]
            if learned then
                return learned.SkillType == game.GRADIENT and "gradient" or "skill"
            end
        end,
        lumina_cost = function(passive)
            mastered = mastered or game.collect_mastered()
            if mastered[passive] then
                return price(passive)
            end
        end,
        lumina_points = function(name)
            return game.lumina_points(data(name))
        end,
    }
end

return progress
