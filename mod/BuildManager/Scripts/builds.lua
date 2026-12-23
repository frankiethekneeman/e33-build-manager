-- The builds in a character's folder: which can be used, and using one.

local game = require("game")
local load_build = require("load")
local offered = require("offered")
local validate = require("validate")

local builds = {}

-- Returns the loadout and name of a build the character can use; otherwise nothing, and
-- why not.
local function read_valid(character, path)
    local loaded, owner, loadout, name = pcall(load_build.read, path)
    local problems = loaded and validate(character, loadout) or { game.reason(owner) }
    if #problems == 0 then
        return loadout, name
    end
    return nil, game.reject(path, problems)
end

-- Returns the usable builds as { name, path, shared, cost }, and the rest as
-- { file, problems }.
function builds.list(character)
    local usable, failures = {}, {}
    for _, found in ipairs(offered(character)) do
        local loadout, name = read_valid(character, found.path)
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

-- Checks again first: things may have changed while the list was up.
function builds.use(character, path)
    local loadout, name = read_valid(character, path)
    if loadout then
        game.log(string.format("loading %q for %s", name, character))
        require("apply")(character, loadout)
        require("refresh")()
    end
end

return builds
