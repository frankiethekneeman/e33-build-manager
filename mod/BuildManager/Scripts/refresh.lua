-- Redraws the open character page or party screen, so it shows what apply changed.

local game = require("game")

local CARDS = { "", "_1", "_2", "_3", "_4" }

---@param page PartyPage the party screen
local function redraw_cards(page)
    for _, suffix in ipairs(CARDS) do
        local card = page["WBP_TeamCard_CharacterStatus" .. suffix] --[[@as TeamCard]]
        if card:IsValid() and card.CharacterData:IsValid() then
            card:LoadCharacter(card.CharacterData)
        end
    end
end

--- Redraws the open character page or party screen, so it shows what apply changed.
return function()
    local page, shown = game.find_open_page()
    if page then
        -- Reload with the character it is already showing, so it never switches. The character
        -- comes with the page.
        ---@cast shown CharacterData
        page:BPI_LoadCharacter(shown)
        return
    end
    local party = game.find_party_page()
    if party then
        redraw_cards(party)
    end
end
