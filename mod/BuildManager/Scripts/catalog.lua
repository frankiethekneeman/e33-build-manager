-- Everything that can be put in a build, and how far along the party is, for whoever writes
-- or advises on builds: catalog.json, beside the Builds folder. It gives each thing's
-- internal name, which a build file needs, and the name the game shows. Only what the
-- player has is in it. It only reads the game.

local game = require("game")
local json = require("vendor.json")
local folder = require("folder")
local skill_entries = require("skills")
local weapon_entries = require("weapons")
local weapon_upgrades = require("weapon_upgrades")
local release = require("release")

local FILE = "catalog.json"
local COLOURS = "Consumable_LuminaPoint"
local MATERIAL = "^UpgradeMaterial_Level(%d+)$"
-- Learns skills from enemies, so has no use for skill points or for a tree to spend them on.
local NO_SKILL_POINTS = "Monoco"
local SKILL_KEYS = {
    "id",
    "name",
    "unlockCost",
    "requiresItem",
    "linkedTo",
    "apCost",
    "element",
    "target",
    "stains",
    "wheel",
    "foretell",
    "rank",
    "stance",
    "breaks",
    "description",
}

local WEAPON_KEYS = {
    "id",
    "name",
    "level",
    "element",
    "power",
    "stats",
    "scaling",
    "passives",
    "upgrades",
}
local PICTO_KEYS = { "id", "name", "level", "cost", "mastered", "stats", "description" }
local LUMINA_KEYS = { "id", "name", "cost", "description" }
-- As a build file orders them.
local LOADOUT_KEYS = { "weapon", "pictos", "luminas", "skills" }

local catalog = {}

local function describe(item)
    return {
        id = item.ItemDefinitionID:ToString(),
        name = item.ItemStaticData[game.ITEM_NAME]:ToString(),
        level = item.CurrentLevel,
    }
end

-- Each weapon among the items, once, as { item, entry }: the entry holds all that does not
-- depend on who has it in hand.
local function describe_weapons(items)
    local upgrades = weapon_upgrades.read(items)
    local weapons = {}
    for _, item in ipairs(items) do
        if game.is_weapon(item) then
            local entry = weapon_entries.add_details(describe(item), item)
            entry.upgrades = upgrades[item]
            weapons[#weapons + 1] = { item = item, entry = entry }
        end
    end
    return weapons
end

-- The entries of the weapons the character can use, each with its power in their hands.
local function list_weapons(data, weapons)
    local found = {}
    for _, weapon in ipairs(weapons) do
        if game.can_wield(data, weapon.item) then
            -- A copy: another character's power for the same weapon differs.
            local entry = { power = weapon_entries.read_power(data, weapon.item) }
            for key, value in pairs(weapon.entry) do
                entry[key] = value
            end
            found[#found + 1] = entry
        end
    end
    return found
end

-- Returns the learned skills that take a slot, the Gradient Attacks, which do not, and
-- those still to be learned.
local function list_skills(data, held, buys)
    local skills, gradients = {}, {}
    local learnt = game.collect_skills(game.find_skill_system(data))
    for _, skill in pairs(learnt) do
        local into = skill.SkillType == game.GRADIENT and gradients or skills
        into[#into + 1] = skill_entries.describe(skill)
    end
    local unlearned = buys and skill_entries.list_unlearned(data, learnt, held) or {}
    return skills, gradients, unlearned
end

local function list_characters(weapons, stacks)
    local characters = {}
    for _, member in ipairs(game.list_roster()) do
        local data = member.data
        local buys = member.id ~= NO_SKILL_POINTS
        local skills, gradients, unlearned = list_skills(data, stacks, buys)
        characters[#characters + 1] = {
            id = member.id,
            name = data.CharacterDefinition[game.CHARACTER_NAME]:ToString(),
            level = data.CurrentLevel,
            skillPoints = buys and game.skill_points(data) or nil,
            luminaPoints = game.lumina_points(data),
            weapons = list_weapons(data, weapons),
            skills = skills,
            gradientAttacks = gradients,
            unlearnedSkills = unlearned,
            -- Monoco is the one with a wheel.
            maskWheel = member.id == NO_SKILL_POINTS and skill_entries.mask_wheel() or nil,
        }
    end
    return characters
end

-- What each character has on, in the shape a build file gives it.
local function list_loadouts()
    local loadouts = {}
    for _, member in ipairs(game.list_roster()) do
        loadouts[#loadouts + 1] = { character = member.id, loadout = game.read_loadout(member.data) }
    end
    return loadouts
end

local function list_pictos(items, mastered)
    local pictos = {}
    for _, item in ipairs(items) do
        if game.is_picto(item) then
            local picto = describe(item)
            picto.cost = game.lumina_cost(picto.id)
            picto.mastered = mastered[picto.id] == true
            picto.stats = game.read_stats(item)
            picto.description = game.describe_passive(picto.id).description
            pictos[#pictos + 1] = picto
        end
    end
    return pictos
end

local function list_luminas(mastered)
    local luminas = {}
    for id in pairs(mastered) do
        local lumina = game.describe_passive(id)
        lumina.id, lumina.cost = id, game.lumina_cost(id)
        luminas[#luminas + 1] = lumina
    end
    return luminas
end

local function list_materials(stacks)
    local materials = {}
    for id, stack in pairs(stacks) do
        local tier = id:match(MATERIAL)
        if tier then
            materials[#materials + 1] =
                { id = id, name = stack.name, tier = math.tointeger(tier), count = stack.amount }
        end
    end
    return materials
end

-- The fields that hold names and amounts, so are objects even when empty. json writes every
-- empty table as a list.
local OBJECTS = { upgradeNeeds = true, produces = true, scaling = true, stats = true }

local encode_value

-- JSON laid out for a person to read: fields in the order named, one thing to a line.
local function encode_line(entry, keys)
    local fields = {}
    for _, key in ipairs(keys) do
        if entry[key] ~= nil then
            fields[#fields + 1] = json.encode(key) .. ": " .. encode_value(key, entry[key])
        end
    end
    return "{ " .. table.concat(fields, ", ") .. " }"
end

function encode_value(key, value)
    if OBJECTS[key] and next(value) == nil then
        return "{}"
    end
    if type(value) ~= "table" or next(value) == nil then
        return json.encode(value)
    end
    if value[1] ~= nil then
        local items = {}
        for position, item in ipairs(value) do
            items[position] = encode_value(key, item)
        end
        return "[ " .. table.concat(items, ", ") .. " ]"
    end
    -- An object within a line, its fields by name so that every export orders them alike.
    local keys = {}
    for name in pairs(value) do
        keys[#keys + 1] = name
    end
    table.sort(keys)
    return encode_line(value, keys)
end

local function encode_list(entries, encode, indent)
    if #entries == 0 then
        return "[]"
    end
    local lines = {}
    for position, entry in ipairs(entries) do
        lines[position] = indent .. "  " .. encode(entry)
    end
    return "[\n" .. table.concat(lines, ",\n") .. "\n" .. indent .. "]"
end

local function encode_things(entries, keys, indent)
    return encode_list(entries, function(entry)
        return encode_line(entry, keys)
    end, indent)
end

local function encode_loadout(entry)
    return string.format(
        '{ "character": %s, "loadout": %s }',
        json.encode(entry.character),
        encode_line(entry.loadout, LOADOUT_KEYS)
    )
end

local function encode_character(character)
    local fields = {
        { "id", json.encode(character.id) },
        { "name", json.encode(character.name) },
        { "level", json.encode(character.level) },
        { "skillPoints", json.encode(character.skillPoints) },
        { "luminaPoints", json.encode(character.luminaPoints) },
        { "maskWheel", character.maskWheel and json.encode(character.maskWheel) },
        { "weapons", encode_things(character.weapons, WEAPON_KEYS, "      ") },
        { "skills", encode_things(character.skills, SKILL_KEYS, "      ") },
        { "gradientAttacks", encode_things(character.gradientAttacks, SKILL_KEYS, "      ") },
        { "unlearnedSkills", encode_things(character.unlearnedSkills, SKILL_KEYS, "      ") },
    }
    local lines = {}
    for _, field in ipairs(fields) do
        if field[2] then
            lines[#lines + 1] = '      "' .. field[1] .. '": ' .. field[2]
        end
    end
    return "{\n" .. table.concat(lines, ",\n") .. "\n    }"
end

local function encode(found)
    local layout = '{\n  "$schema": %s,\n  "party": %s,\n  "loadouts": %s,\n  "coloursOfLumina": %s,\n'
        .. '  "upgradeMaterials": %s,\n'
        .. '  "characters": %s,\n  "pictos": %s,\n  "luminas": %s\n}\n'
    return string.format(
        layout,
        json.encode(release.schema("catalog")),
        json.encode(found.party),
        encode_list(found.loadouts, encode_loadout, "  "),
        json.encode(found.colours),
        encode_things(found.materials, { "id", "name", "tier", "count" }, "  "),
        encode_list(found.characters, encode_character, "  "),
        encode_things(found.pictos, PICTO_KEYS, "  "),
        encode_things(found.luminas, LUMINA_KEYS, "  ")
    )
end

-- Writes the catalog over any older one, and returns the file's name.
function catalog.save()
    local items = game.list_items()
    local mastered = game.collect_mastered()
    local stacks = game.collect_stacks()
    -- All of it is read before the file is opened, so a failure leaves the old one whole.
    local text = encode({
        party = game.list_party(),
        loadouts = list_loadouts(),
        colours = stacks[COLOURS] and stacks[COLOURS].amount or 0,
        materials = list_materials(stacks),
        characters = list_characters(describe_weapons(items), stacks),
        pictos = list_pictos(items, mastered),
        luminas = list_luminas(mastered),
    })
    local path = folder.beside(FILE)
    local file = assert(io.open(path, "w"), "cannot write " .. path)
    assert(file:write(text))
    assert(file:close())
    game.log("wrote " .. FILE)
    return FILE
end

return catalog
