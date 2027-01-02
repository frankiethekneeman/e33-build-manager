-- Party builds: a file in Builds/Party names the build each character is to wear:
--   { "name": "Boss", "builds": { "Maelle": "Boss", "Sciel": "Boss" } }
-- or one build name for every character there is:
--   { "name": "Empty", "everyone": "Empty" }
-- Characters it does not cover are left alone, and who is in the party does not change.

local game = require("game")
local json = require("vendor.json")
local folder = require("folder")
local load_build = require("load")
local offered = require("offered")
local validate = require("validate")
local names = require("names")

local parties = { FOLDER = "Party" }

--- One character's part in a party build.
---@class PartyMember
---@field character string internal name
---@field build string? the name of the build they are to wear; nil, while a party build is
--- being made, for what they have on
---@field loadout Loadout? that build's, once it has been found

---@param build string a build's name
---@return PartyMember[] members every character the player has, each to wear it
local function everyone(build)
    local members = {}
    for position, member in ipairs(game.list_roster()) do
        members[position] = { character = member.id, build = build }
    end
    return members
end

--- Unchecked: a party file's JSON, which this checks.
---@param builds any a party file's "builds": build names by character
---@return PartyMember[] members it is an error if it is not such a pairing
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

--- Reads a party file. It is an error if it is not well formed.
---@param path string
---@return string name
---@return PartyMember[] members in order of character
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

---@param character string internal name
---@param name string a build's name
---@return Loadout loadout of the one build of that name the character is offered; it is an
--- error for there to be none, or more than one
local function find_build(character, name)
    assert(game.find_character(character), "you have no character called " .. character)
    local found = {}
    for _, build in ipairs(offered(character)) do
        if build.name == name then
            local _, loadout = load_build.read(build.path)
            found[#found + 1] = loadout
        end
    end
    local called = " build called " .. names.quoted(name)
    assert(#found > 0, names.character(character) .. " has no" .. called)
    assert(#found == 1, names.character(character) .. " has more than one" .. called)
    return found[1]
end

---@param member PartyMember
---@return Loadout loadout what they are to wear; it is an error if there is none to be had
local function loadout_of(member)
    if member.build then
        return find_build(member.character, member.build)
    end
    return assert(member.loadout, member.character .. " has nothing to wear")
end

--- Every reason the party cannot be dressed. Fills in the loadout of each member who names a
--- build; one who does not must come with theirs.
---@param members PartyMember[]
---@return string[] problems empty if it can
function parties.problems(members)
    local problems, dressed, claimed = {}, {}, {}
    for _, member in ipairs(members) do
        dressed[member.character] = true
    end
    for _, member in ipairs(members) do
        local found, loadout = pcall(loadout_of, member)
        if not found then
            problems[#problems + 1] = game.reason(loadout)
        else
            member.loadout = loadout
            -- Every member's Pictos come off first, so they are free to one another.
            for _, problem in ipairs(validate(member.character, loadout, dressed)) do
                problems[#problems + 1] = names.character(member.character) .. ": " .. problem
            end
            for _, id in ipairs(loadout.pictos) do
                if claimed[id] then
                    problems[#problems + 1] = string.format(
                        "Picto %s is wanted by %s and %s",
                        names.item(id),
                        names.character(claimed[id]),
                        names.character(member.character)
                    )
                end
                claimed[id] = member.character
            end
        end
    end
    return problems
end

---@param path string a party file
---@return string? name nil if the party build cannot be used
---@return PartyMember[]|Failure members_or_failure its members, or else what was wrong
local function read_valid(path)
    local loaded, name, members = pcall(read, path)
    local problems = loaded and parties.problems(members) or { game.reason(name) }
    if #problems == 0 then
        return name, members
    end
    return nil, game.reject(path, problems)
end

--- A party build that can be used.
---@class Party
---@field name string
---@field path string

---@return Party[] usable
---@return Failure[] failures
function parties.list()
    local usable, failures = {}, {}
    for _, path in ipairs(folder.list(parties.FOLDER)) do
        local name, failure = read_valid(path)
        if name then
            usable[#usable + 1] = { name = name, path = path }
        else
            ---@cast failure Failure
            -- One that can still be read can be edited into one that works.
            local readable, broken = pcall(read, path)
            if readable then
                failure.party = { name = broken, path = path }
            end
            failures[#failures + 1] = failure
        end
    end
    return usable, failures
end

--- Whether a party file, usable or not, already has this name.
---@param name string
---@return boolean
function parties.taken(name)
    for _, path in ipairs(folder.list(parties.FOLDER)) do
        if load_build.name(path) == name then
            return true
        end
    end
    return false
end

--- Who a party file names, and the build each is to wear. It is an error if it is not well
--- formed.
---@param path string a party file
---@return PartyMember[] members
function parties.members(path)
    local _, members = read(path)
    return members
end

---@param character string internal name
local function strip_pictos(character)
    local data = assert(game.find_character(character), character .. " was not found")
    for _, gear in ipairs(game.list_gear(data)) do
        if gear.kind == game.PICTO then
            data:UnequipItemInstanceInSlot(game.slot(gear.kind, gear.index))
        end
    end
end

--- Dresses the party. It is checked again first, then every member's Pictos come off before
--- anyone is dressed, as one may be moving from a member to another.
---@param path string a party file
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
