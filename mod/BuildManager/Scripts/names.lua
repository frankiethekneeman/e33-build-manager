-- How a message names a thing: as the game shows it, so that it is recognised, and then by
-- the internal name in brackets, which is what a build file has to say. A thing the game
-- has no name for, such as a mistyped one, goes by what was written. Names of things are
-- quoted, to show where they start and end; characters' are not.

local game = require("game")
local skills = require("skills")

-- Every item there is, owned or not, by internal name.
local ITEMS = "/Game/jRPGTemplate/Datatables/DT_jRPG_Items_Composite.DT_jRPG_Items_Composite"

local names = {}

--- The game's font draws a straight `"` as a closing quote at either end, so these are
--- the real pair.
---@param text string
---@return string
function names.quoted(text)
    return "“" .. text .. "”"
end

---@param id string an internal name
---@param find fun(): string gives the name the game shows; may fail when there is none
---@param mark fun(text: string): string quotes the name, or leaves it be
---@return string
local function word(id, find, mark)
    local found, shown = pcall(find)
    if found and shown ~= "" and shown ~= id then
        return string.format("%s (%s)", mark(shown), id)
    end
    return mark(id)
end

---@param text string
---@return string
local function bare(text)
    return text
end

---@param id string a weapon's or Picto's internal name
---@return string
function names.item(id)
    return word(id, function()
        local items = game.find_object(ITEMS) --[[@as ItemTable]]
        local name = items:FindRow(id)[game.ITEM_NAME] --[[@as FText]]
        return name:ToString()
    end, names.quoted)
end

---@param id string a passive's internal name, as a Lumina is listed
---@return string
function names.passive(id)
    return word(id, function()
        return game.lumina_name(id)
    end, names.quoted)
end

---@param id string a character's internal name
---@return string
function names.character(id)
    return word(id, function()
        local data = assert(game.find_character(id))
        local name = data.CharacterDefinition[game.CHARACTER_NAME] --[[@as FText]]
        return name:ToString()
    end, bare)
end

---@param id string a skill's internal name
---@param data CharacterData whose skill it is, learned or not
---@return string
function names.skill(id, data)
    return word(id, function()
        return skills.find(data, id).Name:ToString()
    end, names.quoted)
end

return names
