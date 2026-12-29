-- load_build.read(path) reads a build file and returns character, loadout, name.
-- A build file is JSON: { "name": ..., "character": ..., "loadout": { "weapon": ...,
-- "pictos": [...], "luminas": [...], "skills": [...] } }, kept in a folder named for
-- its character. One in the Everyone folder names no character and suits any: its
-- character comes back as nil. Without a weapon, a character keeps the one they hold.
-- It is data only: nothing in it is ever run.

local json = require("vendor.json")

local LISTS = { "pictos", "luminas", "skills" }

local load_build = { EVERYONE = "Everyone" }

---@param path string
---@return string text it is an error if the file cannot be opened
local function read_text(path)
    local file = assert(io.open(path, "r"), "cannot open " .. path)
    local text = file:read("a")
    file:close()
    return text
end

--- Unchecked: this is the check.
---@param value any
---@param kind type the type it has to be
---@param label string finishes "the build file needs ..." when it is not
---@return any value
local function require_type(value, kind, label)
    assert(type(value) == kind, "the build file needs " .. label)
    return value
end

--- Reads a build file. It is an error if the file is not a well-formed build; whether a
--- character can wear it is validate's question.
---@param path string
---@return string? character nil for a build in the Everyone folder
---@return Loadout loadout
---@return string name
function load_build.read(path)
    local build = require_type(json.decode(read_text(path)), "table", "to be an object")
    local name = require_type(build.name, "string", "a name")
    local folder = path:match("([^\\/]+)[\\/][^\\/]+$")
    local shared = folder == load_build.EVERYONE
    if shared then
        assert(build.character == nil, "a build in the Everyone folder names no character")
    else
        require_type(build.character, "string", "a character")
    end
    local loadout = require_type(build.loadout, "table", "a loadout")
    if loadout.weapon ~= nil then
        require_type(loadout.weapon, "string", "a weapon's name")
    end
    for _, key in ipairs(LISTS) do
        for _, name in ipairs(require_type(loadout[key], "table", "a list of " .. key)) do
            require_type(name, "string", "names in " .. key)
        end
    end
    if not shared then
        local character = build.character
        assert(folder == character, "a " .. character .. " build is in the " .. tostring(folder) .. " folder")
    end
    return build.character, loadout, name
end

return load_build
