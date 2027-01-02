-- The builds in a character's folder: which can be used, and using one.

local game = require("game")
local load_build = require("load")
local offered = require("offered")
local validate = require("validate")
local equipped = require("equipped")
local progress = require("progress")
local problems = require("problems")

local builds = {}

--- Reads a build file and checks that the character can use it.
---@param character string internal name
---@param path string the build file's full path
---@param check fun(character: string, loadout: Loadout): Problem[] what may rule it out
---@return Loadout? loadout nil if the build cannot be used
---@return string|Failure name_or_failure the build's name, or else what was wrong
local function read_valid(character, path, check)
    local loaded, owner, loadout, name = pcall(load_build.read, path)
    local found = loaded and check(character, loadout) or { problems.caught(owner) }
    if #found == 0 then
        return loadout, name
    end
    return nil, problems.reject(path, found)
end

---@param base Equipped
---@return fun(character: string, loadout: Loadout): Problem[] check whether a character can be
--- put in a loadout, with everyone else as they are
local function against(base)
    return function(character, loadout)
        return equipped.problems(base, { { character = character, loadout = loadout } })
    end
end

---@param character string internal name
---@param check fun(character: string, loadout: Loadout): Problem[]
---@param known Progress
---@return Build[] usable
---@return Failure[] failures the files that are not offered
local function list(character, check, known)
    local usable, failures = {}, {}
    for _, found in ipairs(offered(character)) do
        local loadout, name = read_valid(character, found.path, check)
        if loadout then
            local cost = 0
            for _, id in ipairs(loadout.luminas) do
                cost = cost + known.lumina_cost(id)
            end
            usable[#usable + 1] = { name = name, path = found.path, shared = found.shared, cost = cost }
        else
            -- The second result of a refusal is what was wrong.
            failures[#failures + 1] = name
        end
    end
    return usable, failures
end

--- The builds the character can be dressed in now.
---@param character string internal name
---@return Build[] usable
---@return Failure[] failures
function builds.list(character)
    local base = equipped.read()
    return list(character, against(base), base.progress)
end

--- The builds that could go in a party build. Who else holds their Pictos is a question about
--- the whole party, asked when it is saved.
---@param character string internal name
---@return Build[] usable
---@return Failure[] failures
function builds.choices(character)
    local known = progress.read()
    return list(character, function(name, loadout)
        return validate.loadout(name, loadout, known)
    end, known)
end

--- Dresses the character in a build. It is checked again first: things may have changed while
--- the list was up.
---@param character string internal name
---@param path string the build file's full path
function builds.use(character, path)
    local loadout, name = read_valid(character, path, against(equipped.read()))
    if loadout then
        game.log(string.format("loading %q for %s", name, character))
        require("apply")(character, loadout)
        require("refresh")()
    end
end

return builds
