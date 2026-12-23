-- Party builds: a file in Builds/Party names the build each character is to wear:
--   { "name": "Boss", "builds": { "Maelle": "Boss", "Sciel": "Boss" } }
-- or one build name for every character there is:
--   { "name": "Empty", "everyone": "Empty" }
-- Characters it does not cover are left alone, and who is in the party does not change.

local game = require("game")
local json = require("json")
local folder = require("folder")
local load_build = require("load")
local offered = require("offered")
local validate = require("validate")

local FOLDER = "Party"

local parties = {}

-- A member for each character the player has.
local function everyone(build)
    local members, seen = {}, {}
    for _, data in ipairs(game.list_characters()) do
        local character = data.HardcodedNameID:ToString()
        if not seen[character] then
            members[#members + 1] = { character = character, build = build }
            seen[character] = true
        end
    end
    return members
end

local function named(builds)
    assert(type(builds) == "table" and next(builds), "a party file needs builds")
    local members = {}
    for character, build in pairs(builds) do
        assert(
            type(character) == "string" and type(build) == "string",
            "builds pairs a character with a build's name"
        )
        members[#members + 1] = { character = character, build = build }
    end
    return members
end

-- Returns the name and the members, as { character, build }, in a steady order.
local function read(path)
    local file = assert(io.open(path, "r"), "cannot open " .. path)
    local text = file:read("a")
    file:close()
    local party = json.decode(text)
    assert(type(party) == "table", "a party file needs to be an object")
    assert(type(party.name) == "string", "a party file needs a name")
    assert(party.builds == nil or party.everyone == nil, "a party file has builds or everyone, not both")
    local members
    if party.everyone == nil then
        members = named(party.builds)
    else
        assert(type(party.everyone) == "string", "everyone is given a build's name")
        members = everyone(party.everyone)
    end
    table.sort(members, function(a, b)
        return a.character < b.character
    end)
    return party.name, members
end

-- The loadout of the one build the character is offered that has the name.
local function find_build(character, name)
    assert(game.find_character(character), "you have no character called " .. character)
    local found = {}
    for _, build in ipairs(offered(character)) do
        if build.name == name then
            local _, loadout = load_build.read(build.path)
            found[#found + 1] = loadout
        end
    end
    assert(#found > 0, character .. " has no build called " .. name)
    assert(#found == 1, character .. " has more than one build called " .. name)
    return found[1]
end

-- Fills in each member's loadout and returns every reason the party cannot be dressed.
local function find_problems(members)
    local problems, dressed, claimed = {}, {}, {}
    for _, member in ipairs(members) do
        dressed[member.character] = true
    end
    for _, member in ipairs(members) do
        local found, loadout = pcall(find_build, member.character, member.build)
        if not found then
            problems[#problems + 1] = game.reason(loadout)
        else
            member.loadout = loadout
            -- Every member's Pictos come off first, so they are free to one another.
            for _, problem in ipairs(validate(member.character, loadout, dressed)) do
                problems[#problems + 1] = member.character .. ": " .. problem
            end
            for _, id in ipairs(loadout.pictos) do
                if claimed[id] then
                    problems[#problems + 1] =
                        string.format("Picto %s is wanted by %s and %s", id, claimed[id], member.character)
                end
                claimed[id] = member.character
            end
        end
    end
    return problems
end

-- Returns the name and members of a usable party build; otherwise nothing, and why not.
local function read_valid(path)
    local loaded, name, members = pcall(read, path)
    local problems = loaded and find_problems(members) or { game.reason(name) }
    if #problems == 0 then
        return name, members
    end
    return nil, game.reject(path, problems)
end

-- Returns the usable party builds as { name, path }, and the rest as { file, problems }.
function parties.list()
    local usable, failures = {}, {}
    for _, path in ipairs(folder.list(FOLDER)) do
        local name, failure = read_valid(path)
        if name then
            usable[#usable + 1] = { name = name, path = path }
        else
            failures[#failures + 1] = failure
        end
    end
    return usable, failures
end

local function strip_pictos(character)
    local data = assert(game.find_character(character), character .. " was not found")
    for _, gear in ipairs(game.list_gear(data)) do
        if gear.kind == game.PICTO then
            data:UnequipItemInstanceInSlot(game.slot(gear.kind, gear.index))
        end
    end
end

-- Checks again first, then takes every member's Pictos off before dressing anyone.
function parties.use(path)
    local name, members = read_valid(path)
    if not name then
        return
    end
    game.log(string.format("loading party build %q", name))
    for _, member in ipairs(members) do
        strip_pictos(member.character)
    end
    for _, member in ipairs(members) do
        require("apply")(member.character, member.loadout)
    end
end

return parties
