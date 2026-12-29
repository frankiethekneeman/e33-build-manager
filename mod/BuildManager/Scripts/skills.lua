-- What the catalog says about a skill: its cost, its text, what it does with its owner's
-- mechanic, and where the unlearned ones sit on the tree. It only reads the game.

local game = require("game")

local WHEEL = "/Game/Gameplay/Battle/UniqueMechanics/TransformMasks/BP_UniqueMechanic_TransformMasks_Component"
    .. ".Default__BP_UniqueMechanic_TransformMasks_Component_C"
local NODE = "SkillUnlock_3_15FA1C06433ACE049603919CDF6155FF"
local NODE_SKILL = "Skill_2_9E4FC5804778258FBAA04BBF7F68F799"
local NODE_COST = "UnlockCost_5_E90ABE13467BBA2959E91AB582E679AF"
local NODE_SECRET = "IsSecret_11_8074DE284785FEC2841D2EBBB4749CF3"
local NODE_ITEM = "RequiresUnlockItem_18_D9EBC20F41097DD7517E428E4A57655E"
local EDGE_FROM = "FromNode_6_32316F404B63760858F3DEA3B8F5E4A5"
local EDGE_TO = "ToNode_7_EB85CED44A714A612FB2EEBB8DCC8999"

-- Where the game keeps the enumerations whose values a skill holds.
local ELEMENT = game.ELEMENT
local TARGET = "/Game/jRPGTemplate/Enumerations/E_jRPG_TargetingType.E_jRPG_TargetingType"
local BATTLE = "/Game/Gameplay/Battle/"
local MASK = BATTLE .. "UniqueMechanics/TransformMasks/E_Transform_Masks_Mechanic.E_Transform_Masks_Mechanic"
local STANCE = BATTLE .. "StanceMaelle/E_StanceType.E_StanceType"
local RANK = BATTLE .. "Perfection/E_Perfection_Ranks.E_Perfection_Ranks"
local CHARGE = BATTLE
    .. "UniqueMechanics/Foretell/E_UniqueMechanic_Foretell_ChargeType.E_UniqueMechanic_Foretell_ChargeType"

local skills = {}

--- A record's lists stay when empty, to show that the game lists nothing there.
---@param array UObject a game array of enumeration values
---@param enum string where the game keeps that enumeration
---@return string[] names
local function list(array, enum)
    local found = {}
    array:ForEach(function(_, element)
        found[#found + 1] = game.enum_name(enum, game.unwrap(element))
    end)
    return found
end

---@param map UObject a game map from element to a number of stains
---@return table<string, integer> stains by element's name, leaving out zeroes
local function count(map)
    local found = {}
    map:ForEach(function(key, value)
        local amount = game.unwrap(value)
        local element = amount > 0 and game.enum_name(ELEMENT, game.unwrap(key))
        if element then
            found[element] = amount
        end
    end)
    return found
end

---@param value number
---@return number? value nil for zero or less, so the field is left out
local function positive(value)
    return value > 0 and value or nil
end

-- By a part of the game's class name: the field it fills and how.
local MECHANICS = {
    StainsMechanic = {
        "stains",
        function(part)
            return {
                upgradeNeeds = count(part.OverchargeRequiredStains),
                produces = count(part.ProducedStains),
            }
        end,
    },
    MaskMechanic = {
        "wheel",
        function(part)
            return { upgradedOn = list(part.AnyMaskInList, MASK), turns = part.AdvanceMeter }
        end,
    },
    ForetellMechanic = {
        "foretell",
        -- What the upgraded effect takes. No Foretell is needed to cast.
        function(part)
            local needs = {
                onTargets = positive(part.RequiredForetellSumOnTargets),
                perTarget = positive(part.RequiredForetellPerTarget),
                inBattle = positive(part.RequiredForetellSumInBattle),
                noneOnTargets = part.NoForetellOnTargets or nil,
            }
            return {
                charge = game.enum_name(CHARGE, part.ChargeType),
                upgradeNeeds = needs,
            }
        end,
    },
    PerfectionMechanic = {
        "rank",
        function(part)
            local needs = {
                atLeast = game.enum_name(RANK, part.OverchargeMinimumRank),
                exactly = game.enum_name(RANK, part.OverchargeExactRank),
            }
            return { upgradeNeeds = needs }
        end,
    },
    StanceMechanic = {
        "stance",
        function(part)
            return {
                upgradedIn = list(part.OverchargeStances, STANCE),
                switchesTo = list(part.CanSwitchToStances, STANCE),
            }
        end,
    },
    PerformBreakStun = {
        "breaks",
        function()
            return true
        end,
    },
}

--- The parts of a skill, one of which holds what it does with a mechanic. Most are in the
--- list its native class holds, and a few in the two places its own class adds.
---@param skill UObject
---@return UObject[] parts some may not be valid
local function list_parts(skill)
    local parts = {}
    skill.SkillComponentList:ForEach(function(_, element)
        parts[#parts + 1] = game.unwrap(element)
    end)
    skill.SkillComponents:ForEach(function(_, element)
        parts[#parts + 1] = game.unwrap(element).SkillData
    end)
    parts[#parts + 1] = skill.SkillDataComponent.SkillData
    return parts
end

---@param skill UObject one of the game's skills
---@return table entry what the catalog says of it, with a field for each mechanic it uses
function skills.describe(skill)
    local entry = {
        id = skill.NameID:ToString(),
        name = skill.Name:ToString(),
        apCost = skill.APCost,
        element = game.enum_name(ELEMENT, skill.BaseElementalType),
        target = game.enum_name(TARGET, skill.TargetingType),
        description = game.plain_text(skill.Description:ToString()),
    }
    for _, part in ipairs(list_parts(skill)) do
        if part:IsValid() then
            local mechanic = MECHANICS[part:GetClass():GetFName():ToString():match("_(%a+)_C$")]
            if mechanic then
                entry[mechanic[1]] = mechanic[2](part)
            end
        end
    end
    return entry
end

--- The masks in order round Monoco's wheel as the game sets it up.
---@return string[]? masks nil, with a line in the log, when the wheel cannot be read
function skills.mask_wheel()
    local read, masks = pcall(function()
        local component = game.find_object(WHEEL)
        local found = list(component.MaskList, MASK)
        return #found > 0 and found or list(component.BaseMaskList, MASK)
    end)
    if not read or #masks == 0 then
        game.log("no mask wheel: " .. (read and "its lists are empty" or tostring(masks)))
        return nil
    end
    return masks
end

---@param node table one node of a skill tree
---@param learnt table<string, UObject> from game.collect_skills
---@param held table<string, Stack> from game.collect_stacks
---@return table? entry nil for a skill the player has learned, or one the game keeps hidden:
--- a secret, or one needing an item not held
local function read_node(node, learnt, held)
    local skill = node[NODE_SKILL]
    local item = node[NODE_ITEM].RowName:ToString()
    local needs = item ~= "None" and item or nil
    if learnt[skill.NameID:ToString():lower()] or node[NODE_SECRET] or (needs and not held[needs]) then
        return nil
    end
    local entry = skills.describe(skill)
    entry.unlockCost = node[NODE_COST]
    entry.requiresItem = needs
    entry.linkedTo = {}
    return entry
end

--- Notes on an unlearned skill's entry that it is joined to another. A neighbour that is
--- hidden is not named.
---@param unlearned table<string, table> entries, by name in lower case
---@param learnt table<string, UObject> from game.collect_skills
---@param from string a skill's internal name; nothing happens unless it is unlearned
---@param to string the name of the skill it is joined to
local function link(unlearned, learnt, from, to)
    local entry, other = unlearned[from:lower()], to:lower()
    if entry and (learnt[other] or unlearned[other]) then
        entry.linkedTo[#entry.linkedTo + 1] = to
    end
end

--- The skills on the character's tree still to be learned, each with the skills it is joined
--- to.
---@param data CharacterData
---@param learnt table<string, UObject> from game.collect_skills
---@param held table<string, Stack> from game.collect_stacks
---@return table[] unlearned
function skills.list_unlearned(data, learnt, held)
    local graph = data.SkillGraph
    assert(graph:IsValid(), "a skill tree was not found")
    local unlearned = {}
    graph.Nodes:ForEach(function(_, element)
        local entry = read_node(game.unwrap(element)[NODE], learnt, held)
        if entry then
            unlearned[entry.id:lower()] = entry
        end
    end)
    graph.Edges:ForEach(function(_, element)
        local edge = game.unwrap(element)
        local from, to = edge[EDGE_FROM].NameID:ToString(), edge[EDGE_TO].NameID:ToString()
        link(unlearned, learnt, from, to)
        link(unlearned, learnt, to, from)
    end)
    local found = {}
    for _, entry in pairs(unlearned) do
        found[#found + 1] = entry
    end
    return found
end

return skills
