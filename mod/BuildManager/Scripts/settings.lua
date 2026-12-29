-- The player's settings, in settings.json beside the Builds folder. They are read each
-- time they matter, so a change needs no restart. The mod ships no such file, so an update
-- never writes over one: it is written with the defaults when first wanted.

local folder = require("folder")
local game = require("game")
local json = require("vendor.json")

local FILE = "settings.json"
local DEFAULTS = '{\n  "partyBuilds": true,\n  "loadedToast": true\n}\n'

local settings = {}

---@return table settings what settings.json holds, writing it first if there is none; empty
--- when the defaults apply
local function read()
    local path = folder.beside(FILE)
    local file = io.open(path, "r")
    if not file then
        file = assert(io.open(path, "w"), "cannot write " .. path)
        assert(file:write(DEFAULTS))
        assert(file:close())
        return {}
    end
    local text = file:read("a")
    file:close()
    local readable, found = pcall(json.decode, text)
    if not readable or type(found) ~= "table" then
        game.log(FILE .. " cannot be read, so the defaults apply")
        return {}
    end
    return found
end

--- Whether the party screen is to offer party builds. It does unless told not to.
---@return boolean
function settings.party_builds()
    return read().partyBuilds ~= false
end

--- Whether to say at the title screen that the mod is loaded. It does unless told not to.
---@return boolean
function settings.loaded_toast()
    return read().loadedToast ~= false
end

return settings
