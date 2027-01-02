-- Why something was refused, as data: what kind of problem, and who and what it is about.
-- Words are put to it only where it is read, so that each place can word it as it needs.

local game = require("game")
local names = require("names")

local problems = {}

-- Pictos are the game's own term, which it capitalises.
local PLURALS = { pictos = "Pictos", skills = "skills" }
local TITLES = { weapon = "Weapon", picto = "Picto" }

---@param problem Problem one about an equippable
---@return string name the equippable's, as a message gives it
local function name_equippable(problem)
    local equippable = assert(problem.equippable)
    if equippable.type == "skill" then
        -- A skill's name is read from the character whose it is.
        local data = game.find_character(assert(problem.character)) --[[@as CharacterData]]
        return names.skill(equippable.id, data)
    end
    if equippable.type == "lumina" then
        return names.passive(equippable.id)
    end
    return names.item(equippable.id)
end

---@param characters string[] internal names, at least one
---@return string names as a message lists them: "A", "A and B" or "A, B and C"
local function name_all(characters)
    local shown = {}
    for position, character in ipairs(characters) do
        shown[position] = names.character(character)
    end
    local last = table.remove(shown)
    if #shown == 0 then
        return last
    end
    return table.concat(shown, ", ") .. " and " .. last
end

--- What a player reads for each kind.
---@type table<ProblemKind, fun(problem: Problem): string>
local WORDS = {
    character_not_found = function(problem)
        return assert(problem.character) .. " was not found"
    end,
    no_such_character = function(problem)
        return "You have no character called " .. assert(problem.character)
    end,
    not_owned = function(problem)
        return TITLES[assert(problem.equippable).type] .. " " .. name_equippable(problem) .. " is not owned"
    end,
    not_wieldable = function(problem)
        return name_equippable(problem) .. " is not a weapon this character can use"
    end,
    not_a_picto = function(problem)
        return name_equippable(problem) .. " is not a Picto"
    end,
    listed_twice = function(problem)
        return name_equippable(problem) .. " is listed twice in " .. assert(problem.equippable).type .. "s"
    end,
    too_many = function(problem)
        return string.format(
            "There are %d %s and room for %d",
            problem.count,
            PLURALS[problem.list],
            problem.limit
        )
    end,
    worn = function(problem)
        return "Picto " .. name_equippable(problem) .. " is worn by " .. name_all(assert(problem.wearers))
    end,
    wanted_by_several = function(problem)
        return "Picto " .. name_equippable(problem) .. " is wanted by " .. name_all(assert(problem.wearers))
    end,
    not_learned = function(problem)
        return "Skill " .. name_equippable(problem) .. " is not learned"
    end,
    gradient = function(problem)
        return name_equippable(problem) .. " is a Gradient Attack and takes no skill slot"
    end,
    picto_and_lumina = function(problem)
        return name_equippable(problem) .. " is both a Picto and a Lumina"
    end,
    not_mastered = function(problem)
        return "Picto " .. name_equippable(problem) .. " is not mastered, so it is not available as a Lumina"
    end,
    over_budget = function(problem)
        return string.format("The Luminas cost %d and there are %d points", problem.count, problem.limit)
    end,
    no_build = function(problem)
        local character = names.character(assert(problem.character))
        return character .. " has no build called " .. names.quoted(assert(problem.name))
    end,
    several_builds = function(problem)
        local character = names.character(assert(problem.character))
        return character .. " has more than one build called " .. names.quoted(assert(problem.name))
    end,
    no_weapon = function(problem)
        return assert(problem.character) .. " has no weapon to save"
    end,
    unnamed_build = function()
        return "A build needs a name"
    end,
    unnamed_party = function()
        return "A party build needs a name"
    end,
    empty_party = function()
        return "A party build needs someone in it"
    end,
    name_taken = function(problem)
        return assert(problem.character)
            .. " already has a build called "
            .. names.quoted(assert(problem.name))
    end,
    shared_name_taken = function(problem)
        return "There is already a shared build called " .. names.quoted(assert(problem.name))
    end,
    party_name_taken = function(problem)
        return "There is already a party build called " .. names.quoted(assert(problem.name))
    end,
    unchecked = function(problem)
        return "Could not check: " .. assert(problem.message)
    end,
    error = function(problem)
        return assert(problem.message)
    end,
}

---@param problem Problem
---@return string words what the player reads
function problems.describe(problem)
    local words = WORDS[problem.kind](problem)
    if problem.in_party then
        return names.character(assert(problem.character)) .. ": " .. words
    end
    return words
end

---@param found Problem[]
---@return string[] lines one for each
function problems.describe_all(found)
    local lines = {}
    for position, problem in ipairs(found) do
        lines[position] = problems.describe(problem)
    end
    return lines
end

--- A problem that can be thrown. If nothing catches it, it still reads as its words.
---@param problem Problem
---@return Problem
function problems.throwable(problem)
    return setmetatable(problem, { __tostring = problems.describe })
end

--- Unchecked: anything at all can be thrown.
---@param thrown any what pcall gave when it failed
---@return Problem problem the one thrown, or else one carrying the error's message
function problems.caught(thrown)
    if type(thrown) == "table" then
        return thrown
    end
    return { kind = "error", message = game.reason(thrown) }
end

--- Logs why a file cannot be used.
---@param path string the file's full path
---@param found Problem[] every reason
---@return Failure
function problems.reject(path, found)
    local file = path:match("[^\\/]+$")
    for _, line in ipairs(problems.describe_all(found)) do
        game.log("rejected " .. file .. ": " .. line)
    end
    return { file = file, problems = found }
end

return problems
