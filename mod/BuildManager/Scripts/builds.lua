-- The builds in a character's folder: which can be used, and using one.

local game = require("game")
local load_build = require("load")
local offered = require("offered")
local validate = require("validate")
local problems = require("problems")

local builds = {}

--- Reads a build file and checks that the character can use it.
---@param character string internal name
---@param path string the build file's full path
---@param freed table<string, true>? characters whose Pictos will come off first
---@return Loadout? loadout nil if the build cannot be used
---@return string|Failure name_or_failure the build's name, or else what was wrong
local function read_valid(character, path, freed)
    local loaded, owner, loadout, name = pcall(load_build.read, path)
    local found = loaded and validate(character, loadout, freed) or { problems.caught(owner) }
    if #found == 0 then
        return loadout, name
    end
    return nil, problems.reject(path, found)
end

---@param character string internal name
---@param freed table<string, true>? characters whose Pictos will come off first, as in a
--- party build, so that theirs do not rule a build out
---@return Build[] usable
---@return Failure[] failures the files that are not offered
function builds.list(character, freed)
    local usable, failures = {}, {}
    for _, found in ipairs(offered(character)) do
        local loadout, name = read_valid(character, found.path, freed)
        if loadout then
            local cost = 0
            for _, id in ipairs(loadout.luminas) do
                cost = cost + game.lumina_cost(id)
            end
            usable[#usable + 1] = { name = name, path = found.path, shared = found.shared, cost = cost }
        else
            -- The second result of a refusal is what was wrong.
            failures[#failures + 1] = name
        end
    end
    return usable, failures
end

--- Dresses the character in a build. It is checked again first: things may have changed while
--- the list was up.
---@param character string internal name
---@param path string the build file's full path
function builds.use(character, path)
    local loadout, name = read_valid(character, path)
    if loadout then
        game.log(string.format("loading %q for %s", name, character))
        require("apply")(character, loadout)
        require("refresh")()
    end
end

return builds
