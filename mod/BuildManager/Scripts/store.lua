-- Saving what a character has on as a build file, and the names already in use.
-- Nothing here ever writes over a file.

local game = require("game")
local json = require("vendor.json")
local folder = require("folder")
local offered = require("offered")
local release = require("release")

-- Windows will not give a file these names.
local RESERVED = { "^con$", "^prn$", "^aux$", "^nul$", "^com%d$", "^lpt%d$" }

local store = {}

--- Whether a build the character is offered, usable or not, already has this name.
---@param character string internal name
---@param name string
---@return boolean
function store.taken(character, name)
    for _, build in ipairs(offered(character)) do
        if build.name == name then
            return true
        end
    end
    return false
end

--- A name to suggest for a new build.
---@param character string internal name
---@return string name "Build " and the first number not taken
function store.free_name(character)
    local number = 1
    while store.taken(character, "Build " .. number) do
        number = number + 1
    end
    return "Build " .. number
end

---@param values string[]
---@return string json an array, one name to a line, indented to sit in a loadout
local function encode_names(values)
    local lines = {}
    for position, value in ipairs(values) do
        lines[position] = "      " .. json.encode(value)
    end
    if #lines == 0 then
        return "[]"
    end
    return "[\n" .. table.concat(lines, ",\n") .. "\n    ]"
end

--- A build file, laid out for a person to read and edit. The schema line lets an editor check
--- it.
---@param name string
---@param character string internal name
---@param loadout Loadout
---@return string json
local function encode(name, character, loadout)
    local layout = '{\n  "$schema": %s,\n  "name": %s,\n  "character": %s,\n  "loadout": {\n    "weapon": %s,\n'
        .. '    "pictos": %s,\n    "luminas": %s,\n    "skills": %s\n  }\n}\n'
    return string.format(
        layout,
        json.encode(release.schema("build")),
        json.encode(name),
        json.encode(character),
        json.encode(loadout.weapon),
        encode_names(loadout.pictos),
        encode_names(loadout.luminas),
        encode_names(loadout.skills)
    )
end

---@param name string a build's name
---@return string stem a file name for it, without the extension, that Windows accepts
local function file_stem(name)
    local stem = name:lower():gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
    for _, reserved in ipairs(RESERVED) do
        if stem:match(reserved) then
            return "build-" .. stem
        end
    end
    return stem == "" and "build" or stem
end

---@param path string
---@return boolean
local function exists(path)
    local file = io.open(path, "r")
    if file then
        file:close()
    end
    return file ~= nil
end

--- Saves what the character has on as a new build file in their folder. It is an error if the
--- name is taken, or the character has no weapon.
---@param character string internal name
---@param name string
function store.save(character, name)
    assert(not store.taken(character, name), "there is already a build called " .. name)
    local data = assert(game.find_character(character), character .. " was not found")
    local loadout = game.read_loadout(data)
    assert(loadout.weapon, character .. " has no weapon to save")
    local stem = folder.ensure(character) .. "/" .. file_stem(name)
    local path, number = stem .. ".json", 1
    while exists(path) do
        number = number + 1
        path = stem .. "-" .. number .. ".json"
    end
    local file = assert(io.open(path, "w"), "cannot write " .. path)
    assert(file:write(encode(name, character, loadout)))
    assert(file:close())
    game.log(
        string.format(
            "saved %q for %s: %s, %d Pictos, %d Luminas, %d skills",
            name,
            character,
            loadout.weapon,
            #loadout.pictos,
            #loadout.luminas,
            #loadout.skills
        )
    )
end

---@param path string a build file's full path
function store.delete(path)
    assert(os.remove(path))
    game.log("deleted " .. path:match("[^\\/]+$"))
end

return store
