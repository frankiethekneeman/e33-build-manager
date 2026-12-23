-- validate(character, loadout, freed) lists every reason the loadout cannot be applied.
-- `freed` names characters whose Pictos will come off first, so theirs may be taken.
-- An empty list means it can. It only reads the game.

local game = require("game")

local ITEM_TYPE = "Item_Type_88_2F24F8FB4235429B4DE1399DBA533C78"
local ITEM_SUBTYPE = "Item_Subtype_87_0CE0028F4D632385B61EDABBFBDF5360"
local ALLOWED_SUBTYPES = "AllowedEquipmentSubtypes_30_BFAD31F7402E66AC596911BFA36BF9AF"
local IS_LEARNT = "IsLearnt_9_2561000E49D90653437DE9A45BE2A86D"
local GRADIENT = 2
local LIMITS = { pictos = 3, skills = 6 }

local function check_lists(_, loadout, reject)
    for _, key in ipairs({ "pictos", "luminas", "skills" }) do
        local seen = {}
        for _, name in ipairs(loadout[key]) do
            if seen[name] then
                reject("%s is listed twice in %s", name, key)
            end
            seen[name] = true
        end
        if LIMITS[key] and #loadout[key] > LIMITS[key] then
            reject("there are %d %s and room for %d", #loadout[key], key, LIMITS[key])
        end
    end
end

-- The game would put any weapon in any hand, so check the type ourselves.
local function check_weapon(data, loadout, reject)
    if not loadout.weapon then
        return
    end
    local item = game.find_item(loadout.weapon)
    if not item then
        return reject("weapon %s is not owned", loadout.weapon)
    end
    local subtype = item.ItemStaticData[ITEM_SUBTYPE]
    local fits = false
    data.CharacterDefinition[ALLOWED_SUBTYPES]:ForEach(function(element)
        fits = fits or game.unwrap(element) == subtype
    end)
    if item.ItemStaticData[ITEM_TYPE] ~= game.WEAPON or not fits then
        reject("%s is not a weapon this character can use", loadout.weapon)
    end
end

-- A Picto has one wearer, so never take one from somebody else unasked.
local function check_pictos(data, loadout, reject, freed)
    local own_name = data.HardcodedNameID:ToString()
    for _, id in ipairs(loadout.pictos) do
        local item = game.find_item(id)
        if not item then
            reject("Picto %s is not owned", id)
        elseif item.ItemStaticData[ITEM_TYPE] ~= game.PICTO then
            reject("%s is not a Picto", id)
        end
        for _, other in ipairs(game.list_characters()) do
            local wearer = other.HardcodedNameID:ToString()
            if wearer ~= own_name and not freed[wearer] then
                for _, gear in ipairs(game.list_gear(other)) do
                    if gear.id == id then
                        reject("Picto %s is worn by %s", id, wearer)
                    end
                end
            end
        end
    end
end

local function check_skills(data, loadout, reject)
    local unlocked = game.collect_skills(game.find_skill_system(data))
    for _, name in ipairs(loadout.skills) do
        local skill = unlocked[name:lower()]
        if not skill then
            reject("skill %s is not learned", name)
        elseif skill.SkillType == GRADIENT then
            reject("%s is a Gradient Attack and takes no skill slot", name)
        end
    end
end

-- Mastery is shared by the whole party.
local function collect_mastered()
    local mastered = {}
    FindFirstOf("BP_jRPG_GI_Custom_C").SharedPassiveEffectProgression:ForEach(function(key, value)
        if game.unwrap(value)[IS_LEARNT] then
            mastered[game.unwrap(key):ToString()] = true
        end
    end)
    return mastered
end

local function check_luminas(data, loadout, reject)
    local slotted = {}
    for _, id in ipairs(loadout.pictos) do
        slotted[id] = true
    end
    local mastered = collect_mastered()
    local total = 0
    for _, id in ipairs(loadout.luminas) do
        if slotted[id] then
            reject("%s is both a Picto and a Lumina", id)
        end
        if not mastered[id] then
            reject("Picto %s is not mastered, so it is not available as a Lumina", id)
        else
            total = total + game.lumina_cost(id)
        end
    end
    local budget = data.LuminaMaxPointsFromLevel + data.LuminaMaxPointsFromConsumables
    if total > budget then
        reject("the Luminas cost %d and there are %d points", total, budget)
    end
end

local CHECKS = { check_lists, check_weapon, check_pictos, check_skills, check_luminas }

return function(character, loadout, freed)
    local problems = {}
    local function reject(form, ...)
        problems[#problems + 1] = form:format(...)
    end
    local data = game.find_character(character)
    if not data then
        return { character .. " was not found" }
    end
    for _, check in ipairs(CHECKS) do
        -- A check that cannot run counts against the loadout.
        local ran, problem = pcall(check, data, loadout, reject, freed or {})
        if not ran then
            reject("could not check: %s", game.reason(problem))
        end
    end
    return problems
end
