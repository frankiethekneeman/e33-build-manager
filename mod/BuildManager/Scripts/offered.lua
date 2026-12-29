-- offered(character) lists the build files a character can choose from: those in their own
-- folder, then those in Everyone whose names none of their own use. Each is
-- { path, shared, name }, without a name if the file cannot be read.

local folder = require("folder")
local load_build = require("load")

--- A build file a character can choose.
---@class Offered
---@field path string
---@field shared boolean whether it is in the Everyone folder
---@field name string? nil if the file cannot be read

--- The character's own build files, then those in Everyone whose names none of their own use.
---@param character string internal name
---@return Offered[]
return function(character)
    local found, own = {}, {}
    for _, source in ipairs({ character, load_build.EVERYONE }) do
        local shared = source == load_build.EVERYONE
        for _, path in ipairs(folder.list(source)) do
            ---@type boolean, string?, Loadout?, string?
            local loaded, _, _, name = pcall(load_build.read, path)
            name = loaded and name or nil
            if not (shared and own[name]) then
                found[#found + 1] = { path = path, shared = shared, name = name }
            end
            if name and not shared then
                own[name] = true
            end
        end
    end
    return found
end
