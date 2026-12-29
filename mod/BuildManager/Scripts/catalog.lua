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

--- A weapon among the items, with all of it that does not depend on who has it in hand.
---@class OwnedWeapon
---@field item Weapon
---@field entry WeaponEntry

--- Everything the catalog file is written from.
---@class Found
---@field party string[]
---@field loadouts LoadoutEntry[]
---@field colours integer
---@field materials MaterialEntry[]
---@field characters CharacterEntry[]
---@field pictos PictoEntry[]
---@field luminas Passive[]

--- One thing to a line of the file.
---@alias Entry ItemEntry|SkillEntry|MaterialEntry|Loadout|Passive|MechanicEntry|Amounts

--- What a field of an entry holds.
---@alias Value string|number|boolean|string[]|Passive[]|Upgrade[]|Entry

local catalog = {}

--- What the catalog says of any owned item.
---@param item Item
---@return ItemEntry entry id, name and level
local function describe(item)
    return {
        id = item.ItemDefinitionID:ToString(),
        name = item.ItemStaticData[game.ITEM_NAME]:ToString(),
        level = item.CurrentLevel,
    }
end

--- Describes each weapon once, with all that does not depend on who has it in hand.
---@param items Item[] weapons and Pictos; only the weapons are described
---@return OwnedWeapon[] weapons
local function describe_weapons(items)
    local upgrades = weapon_upgrades.read(items)
    local weapons = {}
    for _, item in ipairs(items) do
        if game.is_weapon(item) then
            local weapon = item --[[@as Weapon]]
            local entry = weapon_entries.add_details(describe(weapon) --[[@as WeaponEntry]], weapon)
            entry.upgrades = upgrades[weapon]
            weapons[#weapons + 1] = { item = weapon, entry = entry }
        end
    end
    return weapons
end

--- The entries of the weapons the character can use, each with its power in their hands.
---@param data CharacterData
---@param weapons OwnedWeapon[] from describe_weapons
---@return WeaponEntry[] entries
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

---@param data CharacterData
---@param held table<string, Stack> what is carried, as some skills need an item to be learned
---@param buys boolean whether the character spends skill points on a tree
---@return SkillEntry[] skills the learned skills that take a slot
---@return SkillEntry[] gradients the Gradient Attacks, which do not
---@return SkillEntry[] unlearned those still to be learned; empty unless `buys`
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

---@param weapons OwnedWeapon[] from describe_weapons
---@param stacks table<string, Stack> from game.collect_stacks
---@return CharacterEntry[] characters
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

--- What each character has on, in the shape a build file gives it.
---@return LoadoutEntry[]
local function list_loadouts()
    local loadouts = {}
    for _, member in ipairs(game.list_roster()) do
        loadouts[#loadouts + 1] = { character = member.id, loadout = game.read_loadout(member.data) }
    end
    return loadouts
end

---@param items Item[] weapons and Pictos; only the Pictos are listed
---@param mastered table<string, true> from game.collect_mastered
---@return PictoEntry[] pictos
local function list_pictos(items, mastered)
    local pictos = {}
    for _, item in ipairs(items) do
        if game.is_picto(item) then
            local picto = describe(item) --[[@as PictoEntry]]
            picto.cost = game.lumina_cost(picto.id)
            picto.mastered = mastered[picto.id] == true
            picto.stats = game.read_stats(item)
            picto.description = game.describe_passive(picto.id).description
            pictos[#pictos + 1] = picto
        end
    end
    return pictos
end

---@param mastered table<string, true> from game.collect_mastered
---@return Passive[] luminas with their ids and costs
local function list_luminas(mastered)
    local luminas = {}
    for id in pairs(mastered) do
        local lumina = game.describe_passive(id)
        lumina.id, lumina.cost = id, game.lumina_cost(id)
        luminas[#luminas + 1] = lumina
    end
    return luminas
end

---@param stacks table<string, Stack> from game.collect_stacks
---@return MaterialEntry[] materials the upgrade materials among them, with their tiers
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

--- JSON laid out for a person to read: fields in the order named, one thing to a line.
---@param entry Entry
---@param keys string[] the fields to write, in order; any the entry lacks are skipped
---@return string
local function encode_line(entry, keys)
    local fields = {}
    for _, key in ipairs(keys) do
        if entry[key] ~= nil then
            fields[#fields + 1] = json.encode(key) .. ": " .. encode_value(key, entry[key])
        end
    end
    return "{ " .. table.concat(fields, ", ") .. " }"
end

---@param key string the field's name, which says whether an empty table is an object
---@param value Value
---@return string json on one line
function encode_value(key, value)
    if
        OBJECTS[key] and next(value --[[@as Entry]]) == nil
    then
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

---@generic T
---@param entries T[]
---@param encode fun(entry: T): string writes one entry
---@param indent string the spaces the list itself sits at
---@return string json one entry to a line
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

---@param entries Entry[]
---@param keys string[] the fields of each to write, in order
---@param indent string the spaces the list itself sits at
---@return string json
local function encode_things(entries, keys, indent)
    return encode_list(entries, function(entry)
        return encode_line(entry, keys)
    end, indent)
end

---@param entry LoadoutEntry
---@return string json
local function encode_loadout(entry)
    return string.format(
        '{ "character": %s, "loadout": %s }',
        json.encode(entry.character),
        encode_line(entry.loadout, LOADOUT_KEYS)
    )
end

---@param character CharacterEntry one of list_characters' entries
---@return string json over several lines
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

---@param found Found everything catalog.save gathered
---@return string json the whole file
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

--- Writes the catalog over any older one.
---@return string file the file's name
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
