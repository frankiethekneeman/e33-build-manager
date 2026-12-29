-- What each weapon's further upgrades take. The game says what the next one takes, and keeps a
-- table by level for the rest, which is believed only when it agrees with what the game says
-- about every weapon. It only reads the game.
--
-- The upgrade system also has cost tables of its own, which are not what it charges.

local game = require("game")

-- A row for each weapon level: what the upgrade into it takes.
local TABLE = "/Game/Gameplay/Pictos/DT_Equipment_ItemQuantityPerWeaponUpgrade"
    .. ".DT_Equipment_ItemQuantityPerWeaponUpgrade"
local ROW_QUANTITY = "ItemQuantity_5_9E027B1A4E53590DB7121089D9DC303E"
local ITEM_ROW = "ItemRow_2_DF0E8C7D4EBE3B8F0568C5945DD8EC54"
local QUANTITY = "ItemQuantity_5_8DE05F14476588F8EE06A2B6EC3B2BC8"
-- Upgrades are priced up to this level, and for at least this many levels.
local UPGRADES_TO, UPGRADES_AT_LEAST = 20, 10

local weapon_upgrades = {}

-- Adds one material an upgrade takes to those found, by the material's name.
local function add_material(materials, quantity)
    materials[quantity[ITEM_ROW].RowName:ToString()] = quantity[QUANTITY]
end

-- What the game says the weapon's next upgrade takes; nothing when it has none.
local function ask(system, item)
    local answer, materials = {}, {}
    system:GetItemInstanceUpgradeCost(item, answer)
    for _, element in ipairs(answer) do
        add_material(materials, game.unwrap(element))
    end
    return materials
end

-- What the table says the upgrade into a level takes; nil past the top level.
local function look_up(quantities, level)
    local row = quantities:FindRow(tostring(level))
    if row then
        local materials = {}
        add_material(materials, row[ROW_QUANTITY])
        return materials
    end
end

local function write_out(materials)
    local parts = {}
    for id, quantity in pairs(materials) do
        parts[#parts + 1] = quantity .. "x " .. id
    end
    table.sort(parts)
    return "{" .. table.concat(parts, ", ") .. "}"
end

-- Whether the table says what the game says about every weapon's next upgrade. A difference
-- goes in the log.
local function agrees(quantities, asked)
    local compared = false
    for item, materials in pairs(asked) do
        if next(materials) then
            local listed = write_out(look_up(quantities, item.CurrentLevel + 1) or {})
            if listed ~= write_out(materials) then
                game.log(
                    string.format(
                        "upgrade costs of %s from level %d: the game says %s, its table %s",
                        item.ItemDefinitionID:ToString(),
                        item.CurrentLevel,
                        write_out(materials),
                        listed
                    )
                )
                return false
            end
            compared = true
        end
    end
    return compared
end

local function list_upgrades(item, next_cost, quantities)
    local level = item.CurrentLevel
    if not quantities then
        return next(next_cost) and { { level = level + 1, materials = next_cost } } or nil
    end
    local upgrades = {}
    for reached = level + 1, math.max(UPGRADES_TO, level + UPGRADES_AT_LEAST) do
        local materials = look_up(quantities, reached)
        if not materials then
            break
        end
        upgrades[#upgrades + 1] = { level = reached, materials = materials }
    end
    return upgrades
end

local function price_all(items)
    local system = game.find_upgrade_system()
    local asked = {}
    for _, item in ipairs(items) do
        if game.is_weapon(item) then
            asked[item] = ask(system, item)
        end
    end
    local quantities = game.find_object(TABLE)
    local trusted = agrees(quantities, asked) and quantities or nil
    local by_weapon = {}
    for item, next_cost in pairs(asked) do
        by_weapon[item] = list_upgrades(item, next_cost, trusted)
    end
    return by_weapon
end

-- Returns the further upgrades of each weapon among the items, by item: for each, the level it
-- reaches and what it takes. With a line in the log, none when the game will not say.
function weapon_upgrades.read(items)
    local read, by_weapon = pcall(price_all, items)
    if not read then
        game.log("no upgrade costs: " .. tostring(by_weapon))
        return {}
    end
    return by_weapon
end

return weapon_upgrades
