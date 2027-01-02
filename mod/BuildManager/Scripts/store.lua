-- Saving what characters have on as build files, deleting them, and refusing names that
-- are in use. No build file is ever written over; only editing a party build rewrites its
-- own file.

local game = require("game")
local json = require("vendor.json")
local folder = require("folder")
local lookaside = require("lookaside")
local offered = require("offered")
local parties = require("parties")
local release = require("release")
local problems = require("problems")

-- Windows will not give a file these names.
local RESERVED = { "^con$", "^prn$", "^aux$", "^nul$", "^com%d$", "^lpt%d$" }

local store = {}

---@param character string internal name
---@param name string
---@return Problem? refusal why they cannot be given a new build of this name; nil if they can
function store.refusal(character, name)
    if name == "" then
        return { kind = "unnamed_build" }
    end
    for _, build in ipairs(offered(character)) do
        if build.name == name then
            if build.shared then
                return { kind = "shared_name_taken", name = name }
            end
            return { kind = "name_taken", character = character, name = name }
        end
    end
    return nil
end

--- A party build saves a build of its name for each member who is to keep what they have
--- on, so the name has to be free for them. Anyone else may already have a build of it.
---@param name string
---@param members PartyMember[] who is to be in it, and the saved build each is to wear, if any
---@return Problem? refusal why no such party build can be saved under this name; nil if
--- one can
function store.party_refusal(name, members)
    if name == "" then
        return { kind = "unnamed_party" }
    end
    if parties.taken(name) then
        return { kind = "party_name_taken", name = name }
    end
    for _, member in ipairs(members) do
        local reason = not member.build and store.refusal(member.character, name)
        if reason then
            return reason
        end
    end
    return nil
end

---@param prefix string
---@param refusal fun(name: string): Problem?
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
---@param members PartyMember[] as for store.party_refusal
---@return string name
function store.free_party_name(members)
    return first_free("Party ", function(name)
        return store.party_refusal(name, members)
    end)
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

---@param path string
---@param text string what the file is to hold, in place of anything it did
local function write(path, text)
    local file = assert(io.open(path, "w"), "cannot write " .. path)
    assert(file:write(text))
    assert(file:close())
    lookaside.forget()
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
    write(path, text)
end

---@param character string internal name
---@return Loadout loadout what they have on; a Problem is thrown if it cannot be saved
local function read_worn(character)
    local data = assert(
        game.find_character(character),
        problems.throwable({ kind = "character_not_found", character = character })
    )
    local loadout = game.read_loadout(data)
    assert(loadout.weapon, problems.throwable({ kind = "no_weapon", character = character }))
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
    assert(not refusal, refusal and problems.throwable(refusal))
    write_build(character, name, read_worn(character))
end

--- Why these characters cannot make up a party build, whatever it is called.
---@param members PartyMember[] who is in it, and the saved build each is to wear, if any
---@return Problem? problem the first there is; nil if they can
function store.party_problem(members)
    if #members == 0 then
        return { kind = "empty_party" }
    end
    local checked = {}
    for position, member in ipairs(members) do
        local worn, loadout = true, nil
        if not member.build then
            worn, loadout = pcall(read_worn, member.character)
            if not worn then
                return problems.caught(loadout)
            end
        end
        checked[position] = { character = member.character, build = member.build, loadout = loadout }
    end
    return parties.problems(checked)[1]
end

--- A party file, laid out like a build file.
---@param name string
---@param members PartyMember[]
---@return string json
local function encode_party(name, members)
    local lines = {}
    for position, member in ipairs(members) do
        lines[position] = "    " .. json.encode(member.character) .. ": " .. json.encode(member.build or name)
    end
    local layout = '{\n  "$schema": %s,\n  "name": %s,\n  "builds": {\n%s\n  }\n}\n'
    return string.format(
        layout,
        json.encode(release.schema("party")),
        json.encode(name),
        table.concat(lines, ",\n")
    )
end

--- Saves a party build. A member who names no build has what they have on saved as one of
--- the party build's name. Nothing is written unless all of it can be.
---@param name string
---@param members PartyMember[] who is in it, and the saved build each is to wear, if any
function store.save_party(name, members)
    local refusal = store.party_refusal(name, members) or store.party_problem(members)
    assert(not refusal, refusal and problems.throwable(refusal))
    local worn = {}
    for _, member in ipairs(members) do
        if not member.build then
            worn[member.character] = read_worn(member.character)
        end
    end
    for _, member in ipairs(members) do
        if not member.build then
            write_build(member.character, name, worn[member.character])
        end
    end
    write_new(parties.FOLDER, name, encode_party(name, members))
    game.log(string.format("saved party build %q", name))
end

--- Changes who a party build holds and which of their builds they wear. It makes no builds.
--- A file nothing would change is left as it is.
---@param party Party
---@param members PartyMember[] each with the name of the build they are to wear
function store.update_party(party, members)
    local problem = store.party_problem(members)
    assert(not problem, problem and problems.throwable(problem))
    local held, kept = {}, 0
    for _, member in ipairs(parties.members(party.path)) do
        held[member.character] = member.build
        kept = kept + 1
    end
    local same = kept == #members
    for _, member in ipairs(members) do
        assert(member.build, member.character .. " has no build named")
        same = same and held[member.character] == member.build
    end
    if same then
        return
    end
    write(party.path, encode_party(party.name, members))
    game.log(string.format("changed party build %q", party.name))
end

---@param path string a build file's full path
function store.delete(path)
    assert(os.remove(path))
    lookaside.forget()
    game.log("deleted " .. path:match("[^\\/]+[\\/][^\\/]+$"))
end

--- A character's own build file.
---@class OwnBuild
---@field character string internal name
---@field path string

--- What deleting a party build takes with it: for each member who wears a build of exactly
--- its name, their own build of that name. A shared build is no one character's, so it
--- stays, as does any build the party build does not use.
---@param party Party
---@return OwnBuild[] builds each character's together
function store.party_builds(party)
    local uses = {}
    for _, member in ipairs(parties.members(party.path)) do
        uses[member.character] = member.build == party.name
    end
    local found = {}
    for _, member in ipairs(game.list_roster()) do
        for _, build in ipairs(uses[member.id] and offered(member.id) or {}) do
            if build.name == party.name and not build.shared then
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
    for _, build in ipairs(store.party_builds(party)) do
        store.delete(build.path)
    end
    store.delete(party.path)
end

return store
