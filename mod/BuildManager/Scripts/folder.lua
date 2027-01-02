-- The folders in the mod's Builds folder: listing one, and making one.

local FILES = "/Script/BlueprintFileUtils.Default__BlueprintFileUtilsBPLibrary"

local lookaside = require("lookaside")

local folder = {}

--- UE4SS only lists folders inside the game, so the builds live in this mod's own folder.
---@return Directory folder the Builds folder, as IterateGameDirectories gives it
local function builds_root()
    return lookaside.remember("Builds", function()
        -- This goes through all of the game's folders, which takes milliseconds.
        local binaries = IterateGameDirectories().Game.Binaries
        -- The Game Pass version keeps its program in a folder of another name.
        return (binaries.Win64 or binaries.WinGDK).ue4ss.Mods.BuildManager.Builds
    end)
end

---@param name string a folder in Builds, which need not exist
---@return string[] paths the full paths of its .json files, sorted
function folder.list(name)
    local found = builds_root()[name]
    local paths = {}
    for _, file in pairs(found and found.__files or {}) do
        if file.__name:match("%.json$") then
            paths[#paths + 1] = file.__absolute_path
        end
    end
    table.sort(paths)
    return paths
end

---@param name string a file in the mod's own folder, beside Builds
---@return string path
function folder.beside(name)
    return builds_root().__absolute_path .. "/../" .. name
end

--- Makes a folder in Builds if it is not there yet.
---@param name string
---@return string path the folder's full path
function folder.ensure(name)
    local path = builds_root().__absolute_path .. "/" .. name
    local files = StaticFindObject(FILES) --[[@as FileLibrary]]
    files:MakeDirectory(path, true)
    return path
end

return folder
