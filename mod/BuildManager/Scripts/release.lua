-- Which release or development install of the mod this is, and where the files that go with
-- it are published.

local folder = require("folder")

local REPOSITORY = "https://raw.githubusercontent.com/frankiethekneeman/e33-build-manager/"

local release = {}

--- version.txt is the one place the version is written.
---@return string? version a number for a release, a branch's name for a development
--- install; nil when it cannot be read
function release.version()
    local read, found = pcall(function()
        local file = assert(io.open(folder.beside("version.txt"), "r"))
        local line = file:read("l")
        file:close()
        return line:match("%S+")
    end)
    return read and found or nil
end

--- Where the schema for a kind of file is, as it was for this version. A release has a tag
--- named for its number; a development install is named for its branch.
---@param kind "build"|"party"|"catalog"
---@return string url
function release.schema(kind)
    -- With no version to go by, the newest is the best guess.
    local version = release.version() or "main"
    local ref = version:match("^%d+%.%d+%.%d+$") and "v" .. version or version
    return REPOSITORY .. ref .. "/schema/" .. kind .. ".schema.json"
end

return release
