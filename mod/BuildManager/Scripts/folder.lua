-- The folders in the mod's Builds folder: listing one, and making one.

local FILES = "/Script/BlueprintFileUtils.Default__BlueprintFileUtilsBPLibrary"

local folder = {}

-- UE4SS only lists folders inside the game, so the builds live in this mod's own folder.
local function builds_root()
    local binaries = IterateGameDirectories().Game.Binaries
    -- The Game Pass version keeps its program in a folder of another name.
    return (binaries.Win64 or binaries.WinGDK).ue4ss.Mods.BuildManager.Builds
end

-- The paths of the build files in the folder, sorted. It need not exist.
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

-- The path of a file of this name beside the Builds folder.
function folder.beside(name)
    return builds_root().__absolute_path .. "/../" .. name
end

-- Returns the folder's path, making the folder if it is not there yet.
function folder.ensure(name)
    local path = builds_root().__absolute_path .. "/" .. name
    StaticFindObject(FILES):MakeDirectory(path, true)
    return path
end

return folder
