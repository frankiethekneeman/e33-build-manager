-- Saving what characters have on as build files, deleting them, and refusing names that
-- are in use. Nothing here ever writes over a file.

local game = require("game")
local json = require("vendor.json")
local folder = require("folder")
local offered = require("offered")
local parties = require("parties")
local release = require("release")

-- Windows will not give a file these names.
local RESERVED = { "^con$", "^prn$", "^aux$", "^nul$", "^com%d$", "^lpt%d$" }

local store = {}

---@param character string internal name
---@param name string
---@return string? reason why they cannot be given a new build of this name; nil if they can
function store.refusal(character, name)
    if name == "" then
        return "A build needs a name"
    end
    for _, build in ipairs(offered(character)) do
        if build.name == name then
            local holder = build.shared and "There is already a shared build"
                or character .. " already has a build"
            return string.format('%s called "%s"', holder, name)
        end
    end
    return nil
end

--- A party build saves a build for every character, so the name has to be free for all.
---@param name string
---@return string? reason why no party build can be saved under this name; nil if one can
function store.party_refusal(name)
    if name == "" then
        return "A party build needs a name"
    end
    if parties.taken(name) then
        return string.format('There is already a party build called "%s"', name)
    end
    for _, member in ipairs(game.list_roster()) do
        local reason = store.refusal(member.id, name)
        if reason then
            return reason
        end
    end
    return nil
end

---@param prefix string
---@param refusal fun(name: string): string?
---@return string name the prefix and the first number not refused
local function first_free(prefix, refusal)
    local number = 1
    while refusal(prefix .. number) do
        number = number + 1
    end
    return prefix .. number
end

--- A name to suggest for a new build.
---@param character string internal name
---@return string name
function store.free_name(character)
    return first_free("Build ", function(name)
        return store.refusal(character, name)
    end)
end

--- A name to suggest for a new party build.
---@return string name
function store.free_party_name()
    return first_free("Party ", store.party_refusal)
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

--- Writes a file in a folder of Builds, named after the build but never over another.
---@param place string the folder
---@param name string the build's name
---@param text string
local function write_new(place, name, text)
    local stem = folder.ensure(place) .. "/" .. file_stem(name)
    local path, number = stem .. ".json", 1
    while exists(path) do
        number = number + 1
        path = stem .. "-" .. number .. ".json"
    end
    local file = assert(io.open(path, "w"), "cannot write " .. path)
    assert(file:write(text))
    assert(file:close())
end

---@param character string internal name
---@return Loadout loadout what they have on; it is an error if it cannot be saved
local function read_worn(character)
    local data = assert(game.find_character(character), character .. " was not found")
    local loadout = game.read_loadout(data)
    assert(loadout.weapon, character .. " has no weapon to save")
    return loadout
end

---@param character string internal name
---@param name string
---@param loadout Loadout
local function write_build(character, name, loadout)
    write_new(character, name, encode(name, character, loadout))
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

--- Saves what the character has on as a new build file in their folder. It is an error if the
--- name is refused, or the character has no weapon.
---@param character string internal name
---@param name string
function store.save(character, name)
    local refusal = store.refusal(character, name)
    assert(not refusal, refusal)
    write_build(character, name, read_worn(character))
end

--- Saves a build of this name for every character, and a party build that wears them.
--- Nothing is written unless everyone can be saved.
---@param name string
function store.save_party(name)
    local refusal = store.party_refusal(name)
    assert(not refusal, refusal)
    local worn = {}
    for position, member in ipairs(game.list_roster()) do
        worn[position] = { character = member.id, loadout = read_worn(member.id) }
    end
    local lines = {}
    for position, member in ipairs(worn) do
        write_build(member.character, name, member.loadout)
        lines[position] = "    " .. json.encode(member.character) .. ": " .. json.encode(name)
    end
    local layout = '{\n  "$schema": %s,\n  "name": %s,\n  "builds": {\n%s\n  }\n}\n'
    local text = string.format(
        layout,
        json.encode(release.schema("party")),
        json.encode(name),
        table.concat(lines, ",\n")
    )
    write_new(parties.FOLDER, name, text)
    game.log(string.format("saved party build %q", name))
end

---@param path string a build file's full path
function store.delete(path)
    assert(os.remove(path))
    game.log("deleted " .. path:match("[^\\/]+[\\/][^\\/]+$"))
end

--- A character's own build file.
---@class OwnBuild
---@field character string internal name
---@field path string

--- What deleting a party build takes with it: each character's own builds of exactly its
--- name. A shared build is no one character's, so it stays.
---@param name string a party build's
---@return OwnBuild[] builds each character's together
function store.party_builds(name)
    local found = {}
    for _, member in ipairs(game.list_roster()) do
        for _, build in ipairs(offered(member.id)) do
            if build.name == name and not build.shared then
                found[#found + 1] = { character = member.id, path = build.path }
            end
        end
    end
    return found
end

--- Deletes a party build and the builds that go with it, the party file last so that a
--- failure leaves it to be deleted again.
---@param party Party
function store.delete_party(party)
    for _, build in ipairs(store.party_builds(party.name)) do
        store.delete(build.path)
    end
    store.delete(party.path)
end

return store
