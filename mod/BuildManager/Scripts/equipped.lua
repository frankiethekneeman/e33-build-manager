-- What everyone has on, and what changes to it would come to. validate judges the loadouts it
-- is handed; reading the game's, laying changes over them and wording what is wrong for
-- whoever is making the change are done here.

local game = require("game")
local validate = require("validate")
local problems = require("problems")
local progress = require("progress")

local equipped = {}

--- What everyone had on when it was read, and what the player had got by then.
---@class Equipped
---@field characters LoadoutEntry[]
---@field unread Problem[] one for each whose loadout could not be read
---@field progress Progress

---@return Equipped
function equipped.read()
    local characters, unread = {}, {}
    for _, member in ipairs(game.list_roster()) do
        local read, loadout = pcall(game.read_loadout, member.data)
        if read then
            characters[#characters + 1] = { character = member.id, loadout = loadout }
        else
            local message = game.reason(loadout)
            unread[#unread + 1] = { kind = "unchecked", character = member.id, message = message }
        end
    end
    return { characters = characters, unread = unread, progress = progress.read() }
end

--- Words a problem for someone making changes: one about anybody else has to say whose it
--- is, and a Picto that only one of those changing is after is simply worn.
---@param problem Problem left as it is
---@param changed table<string, true> who is changing
---@return Problem worded
local function word(problem, changed)
    local worded = {}
    for key, value in pairs(problem) do
        worded[key] = value
    end
    if problem.kind ~= "wanted_by_several" then
        worded.in_party = not changed[problem.character] or nil
        return worded
    end
    local taking, keeping = {}, {}
    for _, character in ipairs(assert(problem.wearers)) do
        table.insert(changed[character] and taking or keeping, character)
    end
    if #taking == 1 then
        worded.kind, worded.character, worded.wearers = "worn", taking[1], keeping
    end
    return worded
end

--- Every reason the changes cannot be made: everyone is judged together, as they would be.
---@param base Equipped
---@param changes LoadoutEntry[]
---@return Problem[] problems
function equipped.problems(base, changes)
    local characters, changed = {}, {}
    for _, change in ipairs(changes) do
        characters[#characters + 1] = change
        changed[change.character] = true
    end
    for _, entry in ipairs(base.characters) do
        if not changed[entry.character] then
            characters[#characters + 1] = entry
        end
    end
    local found = validate.characters(characters, base.progress)
    for _, problem in ipairs(base.unread) do
        if not changed[problem.character] then
            found[#found + 1] = problem
        end
    end
    local worded = {}
    for position, problem in ipairs(found) do
        worded[position] = word(problem, changed)
    end
    return worded
end

--- Judges what is on now. The game cannot have anyone in something it refuses, so whatever
--- is found is a rule here being wrong, and is logged as the bug it is.
---@return Problem[] problems
function equipped.audit()
    local found = equipped.problems(equipped.read(), {})
    for _, problem in ipairs(found) do
        game.log("this is a bug: what is on now was refused: " .. problems.describe(problem))
    end
    return found
end

return equipped
