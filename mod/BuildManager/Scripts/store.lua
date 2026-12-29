-- Saving what a character has on as a build file, and the names already in use.
-- Nothing here ever writes over a file.

local game = require("game")
local json = require("json")
local folder = require("folder")
local offered = require("offered")

-- Windows will not give a file these names.
local RESERVED = { "^con$", "^prn$", "^aux$", "^nul$", "^com%d$", "^lpt%d$" }

local store = {}

-- Whether a build the character is offered, usable or not, already has this name.
function store.taken(character, name)
    for _, build in ipairs(offered(character)) do
        if build.name == name then
            return true
        end
    end
    return false
end

-- A name to suggest.
function store.free_name(character)
    local number = 1
    while store.taken(character, "Build " .. number) do
        number = number + 1
    end
    return "Build " .. number
end

local function read_loadout(data)
    local weapon, worn, slotted = nil, {}, {}
    for _, gear in ipairs(game.list_gear(data)) do
        if gear.kind == game.WEAPON then
            weapon = gear.id
        elseif gear.kind == game.PICTO then
            worn[#worn + 1] = gear
            slotted[gear.id] = true
        end
    end
    table.sort(worn, function(a, b)
        return a.index < b.index
    end)
    local loadout = { weapon = weapon, pictos = {}, luminas = {}, skills = {} }
    for position, gear in ipairs(worn) do
        loadout.pictos[position] = gear.id
    end
    local chosen = {}
    data:GetManuallyEquippedPassiveEffects(chosen)
    for _, element in ipairs(chosen) do
        local id = game.unwrap(element):ToString()
        -- A Lumina also worn as a Picto is only the Picto.
        if not slotted[id] then
            loadout.luminas[#loadout.luminas + 1] = id
        end
    end
    game.find_skill_system(data).EquippedSkills:ForEach(function(_, element)
        local skill = game.unwrap(element)
        if skill:IsValid() then
            loadout.skills[#loadout.skills + 1] = skill.NameID:ToString()
        end
    end)
    return loadout
end

-- Laid out for a person to read and edit. The schema line lets an editor check it.
local function encode(name, character, loadout)
    local function list(values)
        local lines = {}
        for position, value in ipairs(values) do
            lines[position] = "      " .. json.encode(value)
        end
        if #lines == 0 then
            return "[]"
        end
        return "[\n" .. table.concat(lines, ",\n") .. "\n    ]"
    end
    local layout = '{\n  "$schema": "../../schema/build.schema.json",\n'
        .. '  "name": %s,\n  "character": %s,\n  "loadout": {\n    "weapon": %s,\n'
        .. '    "pictos": %s,\n    "luminas": %s,\n    "skills": %s\n  }\n}\n'
    return string.format(
        layout,
        json.encode(name),
        json.encode(character),
        json.encode(loadout.weapon),
        list(loadout.pictos),
        list(loadout.luminas),
        list(loadout.skills)
    )
end

local function file_stem(name)
    local stem = name:lower():gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
    for _, reserved in ipairs(RESERVED) do
        if stem:match(reserved) then
            return "build-" .. stem
        end
    end
    return stem == "" and "build" or stem
end

local function exists(path)
    local file = io.open(path, "r")
    if file then
        file:close()
    end
    return file ~= nil
end

function store.save(character, name)
    assert(not store.taken(character, name), "there is already a build called " .. name)
    local data = assert(game.find_character(character), character .. " was not found")
    local loadout = read_loadout(data)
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

function store.delete(path)
    assert(os.remove(path))
    game.log("deleted " .. path:match("[^\\/]+$"))
end

return store
