-- Lookups into the running game, shared by validate and apply.

local game = {}

local TAG = "[BuildManager] "
-- The game's structs carry these generated suffixes on their field names.
game.SLOT_TYPE = "ItemType_4_419B69C74E6D605B52FA82A76F128C96"
game.SLOT_INDEX = "SlotIndex_7_4AC21CC043F87846335A25B9212005AB"
local LUMINA_COST = "LuminaCost_15_BC10A93D48987A14F96279AC521E94CF"
local PASSIVES_TABLE = "/Game/Gameplay/Lumina/DT_PassiveEffects.DT_PassiveEffects"
-- E_jRPG_ItemType in the running game, which numbers these differently from the save.
game.WEAPON = 1
game.PICTO = 2

-- An error's message, without where in our code it arose.
function game.reason(problem)
    return (tostring(problem):gsub("^.-%.lua:%d+: ", ""))
end

-- Logs why a file cannot be used, and returns that as { file, problems }.
function game.reject(path, problems)
    local file = path:match("[^\\/]+$")
    for _, problem in ipairs(problems) do
        game.log("rejected " .. file .. ": " .. problem)
    end
    return { file = file, problems = problems }
end

-- A gear slot, as the game's functions take it.
function game.slot(kind, index)
    return { [game.SLOT_TYPE] = kind, [game.SLOT_INDEX] = index }
end

function game.log(line)
    print(TAG .. line .. "\n")
end

-- UE4SS wraps container elements; values without a wrapper pass through.
function game.unwrap(value)
    local wrapped, inner = pcall(function()
        return value:get()
    end)
    if wrapped then
        return inner
    end
    return value
end

function game.lumina_cost(id)
    return StaticFindObject(PASSIVES_TABLE):FindRow(id)[LUMINA_COST]
end

function game.list_characters()
    return FindAllOf("BP_CharacterData_C") or {}
end

function game.find_character(name)
    for _, data in ipairs(game.list_characters()) do
        if data.HardcodedNameID:ToString() == name then
            return data
        end
    end
end

function game.list_gear(data)
    local gear = {}
    data.EquipmentInstancePerSlot:ForEach(function(key, value)
        local slot = game.unwrap(key)
        local item = game.unwrap(value)
        gear[#gear + 1] = {
            kind = slot[game.SLOT_TYPE],
            index = slot[game.SLOT_INDEX],
            id = item.ItemDefinitionID:ToString(),
            item = item,
        }
    end)
    return gear
end

-- The owned weapon or Picto with this name, if there is one.
function game.find_item(id)
    for _, item in ipairs(FindAllOf("BP_ItemInstance_Gear_C") or {}) do
        if item.ItemDefinitionID:ToString() == id then
            return item
        end
    end
end

-- Skills live on the character's skill system; the lists on the character itself are empty.
function game.find_skill_system(data)
    local system = data.SkillGraphSystem
    assert(system:IsValid(), "skill system was not found")
    return system
end

-- Unlocked skills by lower-cased name.
function game.collect_skills(system)
    local skills = {}
    system.UnlockedSkills:ForEach(function(_, element)
        local skill = game.unwrap(element)
        skills[skill.NameID:ToString():lower()] = skill
    end)
    return skills
end

-- The character page on screen and the character it shows, if one is open.
function game.find_open_page()
    for _, menu in ipairs(FindAllOf("WBP_GM_CharacterMenuContainer_C") or {}) do
        if menu:IsActivated() then
            local page = menu.CurrentActiveWidget
            if not page:IsValid() then
                page = menu.WBP_GM_CharacterOverview
            end
            local shown = page.CurrentCharacterData
            if shown:IsValid() then
                return page, shown
            end
        end
    end
end

-- Whether the menus are being steered with keys or a controller rather than the mouse.
function game.is_navigating(widget)
    local helpers = StaticFindObject("/Script/SandFall.Default__InputBlueprintHelpers")
    return helpers:IsInGamepadOrKeyboardNavigationMode(widget)
end

-- The party overview, if it is the screen being looked at.
function game.find_party_page()
    for _, page in ipairs(FindAllOf("WBP_GM_TeamOverview3D_Page_C") or {}) do
        if page:IsActivated() then
            return page
        end
    end
end

-- ECommonInputType
local GAMEPAD = 1

function game.on_controller()
    return FindFirstOf("CommonInputSubsystem"):GetCurrentInputType() == GAMEPAD
end

return game
