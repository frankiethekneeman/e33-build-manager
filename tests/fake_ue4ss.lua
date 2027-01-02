-- Just enough of UE4SS and the game to run the mod outside it.
lines = {}
print = function(line)
    lines[#lines + 1] = line
end
Key = { RIGHT_MOUSE_BUTTON = "RIGHT_MOUSE_BUTTON", ESCAPE = "ESCAPE" }
for _, arrow in ipairs({ "LEFT_ARROW", "RIGHT_ARROW", "UP_ARROW", "DOWN_ARROW" }) do
    Key[arrow] = arrow
end
binds = {}
RegisterKeyBind = function(key, callback)
    binds[key] = callback
end
hooks, registrations = {}, 0
RegisterHook = function(path, callback)
    hooks[path] = callback
    registrations = registrations + 1
end
RegisterInitGameStatePostHook = function(callback)
    world_started = callback
end
EngineTickAvailable = true
-- What has been asked to happen some frames from now.
local queue = {}
ExecuteInGameThreadAfterFrames = function(_, callback)
    queue[#queue + 1] = callback
end
function frames()
    while #queue > 0 do
        table.remove(queue, 1)()
    end
end
ExecuteInGameThread = function(callback)
    callback()
end
FName = function(value)
    return {
        ToString = function()
            return value
        end,
    }
end

local TYPE = "ItemType_4_419B69C74E6D605B52FA82A76F128C96"
local INDEX = "SlotIndex_7_4AC21CC043F87846335A25B9212005AB"

local function wrap(value)
    return {
        get = function()
            return value
        end,
    }
end

-- A game array: elements arrive wrapped.
local function array(list)
    return {
        ForEach = function(_, visit)
            for i, value in ipairs({ table.unpack(list()) }) do
                visit(i, wrap(value))
            end
        end,
    }
end

local TYPE_FIELD = "Item_Type_88_2F24F8FB4235429B4DE1399DBA533C78"
local SUBTYPE = "Item_Subtype_87_0CE0028F4D632385B61EDABBFBDF5360"
local ALLOWED = "AllowedEquipmentSubtypes_30_BFAD31F7402E66AC596911BFA36BF9AF"

-- What the game calls things on screen, where that is not their internal name.
display_names = {}
levels = {}

local function text(value)
    return {
        ToString = function()
            return value
        end,
    }
end

local DISPLAY_NAME = "Item_DisplayName_89_41C0C54E4A55598869C84CA3B5B5DECA"

-- By weapon: the element's value, and grade values by attribute value.
elements, scalings = {}, {}
-- By item: what it gives at its level, by stat value.
item_stats = {}
-- By weapon, its own attack, and by character, what their attributes add to it.
attack, attribute_bonus = {}, { Lune = 30, Sciel = 70 }
-- By passive: what the game says it does.
passive_texts = {}
-- The wheel of Monoco's masks. The game sorts weapon levels into quality tiers, `tiers` being
-- the last level of each, and gives each passive the tier that unlocks it, as a map or as a
-- table, either way round.
wheel = { 1, 1, 2, 5, 3 }
tiers = { 3, 9, 19, 32 }
unlocks = { [2] = "_First", [3] = "_Second" }
unlocks_as = "map"

foreign = { OthersSword = true }
pictos_by_id = { AutoShell = true, Dodge = true, Fresh = true }

local function item(id)
    local data = {
        [TYPE_FIELD] = pictos_by_id[id] and 2 or 1,
        [SUBTYPE] = foreign[id] and 14 or 0,
        [DISPLAY_NAME] = text(display_names[id] or id),
    }
    return {
        ItemDefinitionID = FName(id),
        ItemStaticData = data,
        CurrentLevel = levels[id] or 1,
        -- What a weapon adds. Its passives are named for the slot they are in.
        CurrentAttributeScaling = enum_map(scalings[id] or {}),
        CurrentStats = enum_map(item_stats[id] or {}),
        WeaponDefinition = {
            BaseDamageType_31_00CBF5EC48FCC5F58D3E21BCCFF7CEAD = elements[id] or 1,
            Level1Lumina_37_784B3E9C481C775586D1A89DCF6D6FD4 = FName(id .. "_First"),
            Level2Lumina_38_82A460E444079A36F26DDCA706CF3CFA = FName(id .. "_Second"),
            Level3Lumina_39_307DE22A4854A7781B622B91C882BC69 = FName("None"),
            Level4Lumina_40_0EB7E00747F0CED5D7259C995D5AB4A7 = FName("None"),
        },
    }
end

owned = { "Scythe", "Potierim", "Lunerim", "AutoShell", "Dodge", "OthersSword", "Fresh" }
weapon = "Potierim"
pictos = { [0] = "AutoShell" }
passives = { "PotierimPassive", "AutoShell", "OldLumina" }
slots = { [0] = "OldSkill", [1] = false }
refused = nil

-- What gear grants comes and goes with it.
local grants = { Potierim = "PotierimPassive", AutoShell = "AutoShell" }

local function remove(list, name)
    for i, value in ipairs(list) do
        if value == name then
            table.remove(list, i)
            return
        end
    end
end

local function skill(id, kind)
    return {
        NameID = FName(id),
        -- Read when asked for, so a test can rename a skill once it is made.
        Name = {
            ToString = function()
                return display_names[id] or id
            end,
        },
        id = id,
        SkillType = kind,
        APCost = 3,
        Description = text(""),
        BaseElementalType = 0,
        TargetingType = 1,
        SkillComponentList = array(function()
            return {}
        end),
        SkillComponents = array(function()
            return {}
        end),
        SkillDataComponent = {
            SkillData = {
                IsValid = function()
                    return false
                end,
            },
        },
        IsValid = function()
            return true
        end,
    }
end
-- What a skill does with its owner's mechanic, as the game's part of that class holds it.
function mechanic(skill_of, class, fields, place)
    fields.IsValid = function()
        return true
    end
    fields.GetClass = function()
        return {
            GetFName = function()
                return FName("BP_SkillDataComponent_" .. class .. "_C")
            end,
        }
    end
    -- Most skills list it in what their native class holds; a few use the two others.
    if place == "single" then
        skill_of.SkillDataComponent = { SkillData = fields }
        return
    end
    skill_of[place or "SkillComponentList"] = array(function()
        return { place and { SkillData = fields } or fields }
    end)
end

function enum_array(values)
    return array(function()
        return values
    end)
end

function enum_map(values)
    return {
        ForEach = function(_, visit)
            for key, value in pairs(values) do
                visit(wrap(key), wrap(value))
            end
        end,
    }
end

-- Every character's skill tree, as { id, cost, secret, item } and pairs of linked ids.
tree_nodes = { { "Immolation", 0 }, { "Wildfire", 2 }, { "Mayhem", 4 } }
tree_edges = { { "Immolation", "Wildfire" }, { "Wildfire", "Mayhem" } }

local function tree_skill(id)
    local made = skill(id, 1)
    made.APCost = #id
    return made
end

local skill_graph = {
    IsValid = function()
        return true
    end,
    Nodes = array(function()
        local nodes = {}
        for i, node in ipairs(tree_nodes) do
            nodes[i] = {
                SkillUnlock_3_15FA1C06433ACE049603919CDF6155FF = {
                    Skill_2_9E4FC5804778258FBAA04BBF7F68F799 = tree_skill(node[1]),
                    UnlockCost_5_E90ABE13467BBA2959E91AB582E679AF = node[2],
                    IsSecret_11_8074DE284785FEC2841D2EBBB4749CF3 = node.secret == true,
                    RequiresUnlockItem_18_D9EBC20F41097DD7517E428E4A57655E = {
                        RowName = FName(node.item or "None"),
                    },
                },
            }
        end
        return nodes
    end),
    Edges = array(function()
        local edges = {}
        for i, edge in ipairs(tree_edges) do
            edges[i] = {
                FromNode_6_32316F404B63760858F3DEA3B8F5E4A5 = tree_skill(edge[1]),
                ToNode_7_EB85CED44A714A612FB2EEBB8DCC8999 = tree_skill(edge[2]),
            }
        end
        return edges
    end),
}

function LoadAsset() end

unlocked = { skill("OldSkill", 1), skill("Immolation", 1), skill("IceGust", 1), skill("Tremor", 2) }
local nothing = {
    IsValid = function()
        return false
    end,
}

local system = {
    IsValid = function()
        return true
    end,
    UnlockedSkills = array(function()
        return unlocked
    end),
    EquippedSkills = array(function()
        local found = {}
        for i = 0, #slots do
            found[i + 1] = nothing
            for _, value in ipairs(unlocked) do
                if value.id == slots[i] then
                    found[i + 1] = value
                end
            end
        end
        return found
    end),
    UnequipSkill = function(_, value)
        for i = 0, #slots do
            if slots[i] == value.id then
                slots[i] = false
            end
        end
    end,
    EquipSkillAtSlot = function(_, value, index)
        slots[index] = value.id
    end,
}

local function gear(visit, kind, index, id)
    visit(wrap({ [TYPE] = kind, [INDEX] = index }), wrap(item(id)))
end

-- What the other character has on. Lune's is in the globals above.
sciel_worn = { weapon = "Scythe", pictos = {}, passives = {}, slots = { [0] = false, [1] = false } }

local characters = {}

local function worn_by_another(own, id)
    for _, other in ipairs(characters) do
        for _, picto in pairs(other.worn.pictos) do
            if other.worn ~= own and picto == id then
                return true
            end
        end
    end
end

local function character(name, worn)
    local skills = {
        IsValid = function()
            return true
        end,
        SkillPointsFromLeveling = 11,
        SkillPointsFromItems = 2,
        CurrentlyUsedSkillPoints = 10,
        UnlockedSkills = array(function()
            return unlocked
        end),
        EquippedSkills = array(function()
            local found = {}
            for i = 0, #worn.slots do
                found[i + 1] = nothing
                for _, value in ipairs(unlocked) do
                    if value.id == worn.slots[i] then
                        found[i + 1] = value
                    end
                end
            end
            return found
        end),
        UnequipSkill = function(_, value)
            for i = 0, #worn.slots do
                if worn.slots[i] == value.id then
                    worn.slots[i] = false
                end
            end
        end,
        EquipSkillAtSlot = function(_, value, index)
            worn.slots[index] = value.id
        end,
    }
    local made = {
        worn = worn,
        IsValid = function()
            return true
        end,
        HardcodedNameID = FName(name),
        SkillGraphSystem = skills,
        LuminaMaxPointsFromLevel = 6,
        LuminaMaxPointsFromConsumables = 4,
        CurrentLevel = 12,
        -- As the game answers, each number in its own table under the number's name.
        GetWeaponInstancePower = function(self, item, total, base, scaling)
            local own = attack[item.ItemDefinitionID:ToString()] or 0
            local bonus = attribute_bonus[self.HardcodedNameID:ToString()]
            total.TotalDamage, base.BaseDamage, scaling.ScalingDamage = own + bonus, own, bonus
        end,
        SkillGraph = skill_graph,
        -- As in the game, the character's own point counts stay empty.
        SkillPointsFromLeveling = 0,
        SkillPointsFromItems = 0,
        CurrentlyUsedSkillPoints = 0,
        CharacterDefinition = {
            -- Read when asked for, so a test can rename a character once they are made.
            CharacterDisplayName_35_7144B79845CDB4D462F0C786FF9C9111 = {
                ToString = function()
                    return display_names[name] or name
                end,
            },
            [ALLOWED] = {
                ForEach = function(_, visit)
                    visit(wrap(0))
                end,
            },
        },
        EquippedPassiveEffects = array(function()
            local names = {}
            for i, value in ipairs(worn.passives) do
                names[i] = FName(value)
            end
            return names
        end),
        EquipmentInstancePerSlot = {
            ForEach = function(_, visit)
                if worn.weapon then
                    gear(visit, 1, 0, worn.weapon)
                end
                local on = {}
                for index, id in pairs(worn.pictos) do
                    on[#on + 1] = { index, id }
                end
                for _, entry in ipairs(on) do
                    gear(visit, 2, entry[1], entry[2])
                end
            end,
        },
        UnequipItemInstanceInSlot = function(_, slot)
            if slot[TYPE] == 1 then
                remove(worn.passives, grants[worn.weapon])
                worn.weapon = nil
            else
                remove(worn.passives, grants[worn.pictos[slot[INDEX]]])
                worn.pictos[slot[INDEX]] = nil
            end
        end,
        EquipItemInstanceInSlot = function(_, slot, new)
            local id = new.ItemDefinitionID:ToString()
            if slot[TYPE] == 2 then
                -- A Picto has one wearer.
                if worn_by_another(worn, id) then
                    return
                end
                worn.pictos[slot[INDEX]] = id
            elseif worn.weapon or id == refused then
                return
            else
                worn.weapon = id
            end
            worn.passives[#worn.passives + 1] = grants[id]
        end,
        UnequipLuminaPassive = function(_, passive)
            remove(worn.passives, passive:ToString())
        end,
        TryEquipLuminaPassive = function(_, passive)
            worn.passives[#worn.passives + 1] = passive:ToString()
        end,
        -- Everything but what the weapon grants: a worn Picto's may be among them.
        GetManuallyEquippedPassiveEffects = function(_, out)
            for _, passive in ipairs(worn.passives) do
                if passive ~= grants[worn.weapon] then
                    out[#out + 1] = wrap(FName(passive))
                end
            end
        end,
    }
    characters[#characters + 1] = made
    return made
end

local lune = character("Lune", _G)
local sciel = character("Sciel", sciel_worn)

local count = 0
local function ignore() end
local function stub()
    return setmetatable({}, {
        __index = function()
            return ignore
        end,
    })
end

function fake_widget(class)
    count = count + 1
    local name = class .. "_" .. count
    local widget = { class = class, children = {} }
    local function adopt(_, child)
        child.parent = widget
        widget.children[#widget.children + 1] = child
        return stub()
    end
    widget.AddChild, widget.AddChildToGrid, widget.AddChildToUniformGrid = adopt, adopt, adopt
    widget.AddChildToOverlay, widget.AddChildToHorizontalBox = adopt, adopt
    widget.SetVisibility = function(_, value)
        widget.visibility = value
    end
    widget.SetContent = adopt
    widget.SetIsSelectable = function(_, selectable)
        widget.selectable = selectable
    end
    widget.SetScrollWhenFocusChanges = function(_, how)
        widget.scroll_with_focus = how
    end
    widget.IsValid = function()
        return true
    end
    widget.GetFullName = function()
        return name
    end
    widget.GetClass = function()
        return {
            GetFName = function()
                return FName(class)
            end,
            class = class,
        }
    end
    widget.GetParent = function()
        return widget.parent
    end
    widget.GetOwningPlayer = function()
        return "player"
    end
    widget.SetText = function(_, text)
        widget.text = text
    end
    widget.GetChildrenCount = function()
        return #widget.children
    end
    widget.GetChildAt = function(_, index)
        return widget.children[index + 1]
    end
    widget.AddToViewport = function(_, depth)
        viewport[widget] = depth or 0
    end
    widget.RemoveFromParent = function()
        viewport[widget] = nil
    end
    return setmetatable(widget, {
        __index = function(_, key)
            if type(key) == "string" and key:match("^Set") then
                return ignore
            end
        end,
    })
end

viewport = {}
redraws = 0
menu_open = true
shown = {
    IsValid = function()
        return true
    end,
    HardcodedNameID = FName("Lune"),
}
local page = fake_widget("WBP_GM_CharacterOverview_C")
page.CurrentCharacterData = shown
page.BPI_LoadCharacter = function(_, character)
    assert(character == shown, "the page must keep its character")
    redraws = redraws + 1
end
overview = page

-- The overview's grid, holding the weapon and Picto column.
grid = fake_widget("GridPanel")
page.WBP_GM_WeaponPictosSlots = fake_widget("WBP_GM_COV_WeaponPictosPanel_C")
grid:AddChild(page.WBP_GM_WeaponPictosSlots)

-- Visit a widget, the parts it names, and everything inside them.
local function walk(widget, visit)
    visit(widget)
    for _, inside in ipairs({ widget.parts or {}, widget.children }) do
        for _, child in ipairs(inside) do
            walk(child, visit)
        end
    end
end

-- The party screen: a card for each character, in a grid inside a scale box inside the
-- grid that holds everything, all on the screen's overlay.
local party_page = fake_widget("WBP_GM_TeamOverview3D_Page_C")
party_open = false
party_page.IsActivated = function()
    return party_open
end
party_root = fake_widget("Overlay")
local panel, scale = fake_widget("GridPanel"), fake_widget("ScaleBox")
party_page.CharacterStatusGrid = fake_widget("GridPanel")
party_root:AddChild(panel)
panel:AddChild(scale)
scale:AddChild(party_page.CharacterStatusGrid)
cards_redrawn = 0
for _, suffix in ipairs({ "", "_1", "_2", "_3", "_4" }) do
    local card = fake_widget("WBP_TeamCard_CharacterStatus_C")
    card.CharacterData = lune
    card.LoadCharacter = function(_, shown_on_it)
        assert(shown_on_it == lune, "a card must keep its character")
        cards_redrawn = cards_redrawn + 1
    end
    party_page["WBP_TeamCard_CharacterStatus" .. suffix] = card
end

-- The player turns to the party screen.
function show_party()
    menu_open, party_open = false, true
    fire("WBP_GM_TeamOverview3D_Page_C:BP_OnActivated", party_page)
end

function leave_party()
    party_open = false
    fire("WBP_GM_TeamOverview3D_Page_C:BP_OnDeactivated", party_page)
end

-- The windows on screen, the one drawn on top last.
local function windows()
    local found = {}
    for widget in pairs(viewport) do
        found[#found + 1] = widget
    end
    table.sort(found, function(a, b)
        return viewport[a] < viewport[b]
    end)
    return found
end

function window_count()
    return #windows()
end

function top_window()
    local found = windows()
    return found[#found]
end

local function on_screen(visit)
    walk(grid, visit)
    walk(party_root, visit)
    -- A label on two windows is found on the upper one.
    for _, widget in ipairs(windows()) do
        walk(widget, visit)
    end
end

-- What the list in the window on top does when focus moves: "follows" it, or "stays".
function on_focus_move()
    local how
    walk(top_window(), function(part)
        how = part.scroll_with_focus or how
    end)
    assert(how, "the list was never told whether to follow focus")
    return how ~= 0 and "follows" or "stays"
end

-- Every line of text in the window on top.
function popup_text()
    local found = {}
    if top_window() then
        walk(top_window(), function(part)
            found[#found + 1] = part.text
        end)
    end
    return table.concat(found, "\n")
end

-- The game closes the window on top by itself, as on Back.
function game_back()
    local window = top_window()
    window.DeactivateWidget()
    fire(window.class .. ":BP_OnDeactivated", window)
end

clear_works = true
create_sets_opened = 0
focused = nil
buttons = {}
local CLICK = "/Script/UMG.Widget:ForceLayoutPrepass"

-- A button's click event, holding whatever is bound to it.
local function event(handlers)
    return {
        GetBindings = function()
            return #handlers > 0 and handlers or nil
        end,
        Clear = function()
            if clear_works then
                handlers = {}
            end
        end,
        Add = function(_, target, name)
            assert(name == "ForceLayoutPrepass", name)
            handlers[#handlers + 1] = function()
                hooks[CLICK](wrap(target))
            end
        end,
    }
end

-- The row of the action the export prompt borrows: as shipped, a tap of its keys will do.
local function input_info()
    return { bActionRequiresHold = false, HoldTime = 0.75, HoldRollbackTime = 0 }
end
sort_row = { KeyboardInputTypeInfo = input_info(), DefaultGamepadInputTypeInfo = input_info() }

-- As the game makes them, borrowed buttons already do something of their own.
-- As in the game, a button that is not yet on screen has no background to reach.
local function background_of(button)
    local background = fake_widget("CommonLazyImage")
    background.IsValid = function()
        local found = false
        on_screen(function(widget)
            found = found or widget == button
        end)
        return found
    end
    background.SetVisibility = function(_, visibility)
        assert(background.IsValid(), "Tried calling a member function but the UObject instance is nullptr")
        background.visibility = visibility
    end
    return background
end

local function borrowed_button()
    local button = fake_widget("WBP_BaseButton_C")
    button.OnButtonBaseClicked = event({
        function()
            create_sets_opened = create_sets_opened + 1
        end,
    })
    button.Background = background_of(button)
    button.rules = {}
    button.focusable = true
    button.SetIsFocusable = function(_, focusable)
        button.focusable = focusable
    end
    button.SetFocus = function()
        focused = button
    end
    button.HasKeyboardFocus = function()
        return focused == button
    end
    button.IsHovered = function()
        return hovered == button
    end
    -- The game binds only on a change of action, copying what the row then says.
    button.SetTriggeringInputAction = function(_, action)
        local name = action.RowName:ToString()
        if name == button.action then
            return
        end
        button.action = name
        button.keys_held = sort_row.KeyboardInputTypeInfo.bActionRequiresHold
        button.pad_held = sort_row.DefaultGamepadInputTypeInfo.bActionRequiresHold
    end
    button.SetNavigationRuleExplicit = function(_, direction, target)
        button.rules[direction] = target
    end
    buttons[#buttons + 1] = button
    return button
end

local function text_of(widget)
    local found = {}
    walk(widget, function(part)
        found[#found + 1] = part.text
    end)
    return table.concat(found)
end

function click(label)
    local button
    on_screen(function(widget)
        if widget.BaseButton and widget.PassiveEffectsSetName.text == label then
            button = widget.BaseButton
        elseif widget.InnerButton and text_of(widget.InnerButton.ButtonContent) == label then
            button = widget.InnerButton
        elseif widget.class == "WBP_BaseButton_C" and widget.parts and text_of(widget) == label then
            button = widget
        elseif label == "Back" and widget.BackButton then
            button = widget.BackButton
        elseif label == "Confirm" and widget.ConfirmButton then
            button = widget.ConfirmButton
        elseif label == "Hold" and widget.HoldConfirmButton then
            button = widget.HoldConfirmButton
        elseif label == "Cancel" and widget.CancelButton then
            button = widget.CancelButton
        end
    end)
    assert(button, "no button says " .. label)
    -- One of the game's buttons that can be selected is toggled by a press.
    if button.selectable ~= false then
        button.selected = not button.selected
    end
    for _, handler in ipairs({ table.unpack(button.OnButtonBaseClicked.GetBindings()) }) do
        handler()
    end
end

-- The button of the banner that says this, to point at.
function banner(label)
    local found
    on_screen(function(widget)
        if widget.BaseButton and widget.PassiveEffectsSetName.text == label then
            found = widget.BaseButton
        end
    end)
    return assert(found, "no banner says " .. label)
end

-- Whether the button of this name at a window's foot can be seen.
function on_show(label)
    local found
    on_screen(function(widget)
        if widget.class == "WBP_BaseButton_C" and widget.parts and text_of(widget) == label then
            found = widget
        end
    end)
    return assert(found, "no foot button says " .. label).visibility ~= 1
end

local function element()
    local entry = fake_widget("WBP_PassiveEffectsSetElement_C")
    entry.BaseButton = borrowed_button()
    entry.PassiveEffectsSetName = fake_widget("CommonTextBlock")
    entry.PassiveEffectsSetName.SetRenderTranslation = function() end
    entry.LuminaPointCounter = fake_widget("WBP_GearSetLuminaPointCounter_C")
    entry.LuminaPointCounter.LuminaPointCount = fake_widget("CommonTextBlock")
    entry.parts = { entry.PassiveEffectsSetName, entry.LuminaPointCounter.LuminaPointCount }
    return entry
end

local function sets_button()
    local opener = fake_widget("WBP_OpenPassiveEffectsSetModalButton_C")
    opener.InnerButton = borrowed_button()
    local content, row = fake_widget("NamedSlot"), fake_widget("HorizontalBox")
    local label = fake_widget("CommonTextBlock")
    label.text = "Lumina Sets"
    local icon = fake_widget("WBP_InputActionBinding_C")
    icon.SetupInputBindingParametersFromExternal = function(_, _, action)
        prompt_key = action.RowName:ToString()
    end
    row:AddChild(icon)
    row:AddChild(fake_widget("WBP_PassiveEffectsSetIcon_C"))
    row:AddChild(label)
    content:AddChild(row)
    opener.InnerButton.ButtonContent = content
    opener.parts = { content }
    return opener
end

-- One of the game's key prompts: `key` is what it is showing.
local function key_prompt()
    local prompt = fake_widget("WBP_InputActionBinding_C")
    prompt.GamepadIconOverlay = fake_widget("Overlay")
    prompt.KeyboardKeyOverlay = fake_widget("Overlay")
    prompt.UniversalKeyboardKey = fake_widget("WBP_SFKey_C")
    prompt.UniversalKeyboardKey.SetKey = function(_, key)
        prompt.key = key.KeyName:ToString()
    end
    local icon = fake_widget("Image")
    icon.SetBrushFromTexture = function(_, texture)
        prompt.key = texture
    end
    prompt.GamepadIconOverlay:AddChild(icon)
    prompt.SetVisibility = function(_, visibility)
        prompt.visibility = visibility
    end
    prompt.UpdateWidget = function()
        prompt.key = nil
    end
    prompt.SetupInputBindingParametersFromExternal = function(_, _, action)
        prompt_key, delete_prompt = action.RowName:ToString(), prompt
    end
    return prompt
end

local function closable(class)
    local window = fake_widget(class)
    window.DeactivateWidget = function()
        window.active = false
    end
    window.ActivateWidget = function()
        window.active = true
    end
    window.IsActivated = function()
        return window.active
    end
    open_window = window
    return window
end

local function text_block(class)
    local made = fake_widget(class)
    made.UpdateText = function()
        made.text = made.ContentText
    end
    return made
end

-- The game's New Lumina Set window: a name field, and a heading somewhere inside.
local function name_window()
    local window = closable("WBP_PassiveEffectsSetCreateModal_C")
    window.ConfirmButton, window.CancelButton = borrowed_button(), borrowed_button()
    local label = fake_widget("WBP_GearSetEditableLabel_C")
    local field = fake_widget("EditableText")
    field.GetText = function()
        return FName(field.text)
    end
    label.GearSetEditableName = field
    label.SetSetID = function(_, name)
        field.text = name
    end
    window.GearSetEditableName = label
    window.InitializeCreateModal = function(_, data)
        window.data = data
    end
    window.ConfirmTextBlock = text_block("WBP_WrappingText_C")
    window.ConfirmTextBlock.text = "Create Set"
    for _, part in ipairs({ "LuminaScrollBox", "LuminaPointCounter", "ScrollHint" }) do
        local lumina = fake_widget(part)
        lumina.SetVisibility = function(_, visibility)
            lumina.visibility = visibility
        end
        window[part] = lumina
    end
    window.parts = { field, window.ConfirmTextBlock, window.ConfirmButton, window.CancelButton }
    return window
end

-- As the game does it: the window closes itself, then the function that did so returns.
local function answer(window, response)
    window.DeactivateWidget()
    for path, callback in pairs(hooks) do
        if path:match("WBP_ModalPopup_C:BP_OnDeactivated$") then
            callback(wrap(window))
        end
    end
    for path, callback in pairs(hooks) do
        if path:match("NotifyUserResponse$") then
            callback(wrap(window), wrap(response))
        end
    end
    frames()
end

-- The game's helper makes its confirmation window, fills it in and shows it.
local helpers = {}
function helpers:CreateModalWindow(title, message, buttons_kind, hold, _, _, out)
    local window = closable("WBP_ModalPopup_C")
    window.CancelButton, window.HoldConfirmButton = borrowed_button(), borrowed_button()
    window.HoldConfirmButton.OnButtonBaseClicked = event({
        function()
            answer(window, 1)
        end,
    })
    window.CancelButton.OnButtonBaseClicked = event({
        function()
            answer(window, 2)
        end,
    })
    window.HoldConfirmTextBlock = text_block("WBP_WrappingText_C")
    window.HoldConfirmTextBlock.text = "Confirm"
    local heading, body = fake_widget("WBP_HeadingText_C"), fake_widget("CommonTextBlock")
    heading.text, body.text = title, message
    window.HoldConfirmActionBinding, window.CancelActionBinding = key_prompt(), key_prompt()
    window.kind, window.hold = buttons_kind, hold
    window.parts = { heading, body, window.HoldConfirmTextBlock }
    window.ActivateWidget()
    window.AddToViewport()
    out.OutputPin = window
end

-- What a key prompt shows: nothing, the game's own drawing, or a key of ours.
function shows(prompt)
    if prompt.visibility == 1 then
        return "nothing"
    end
    return prompt.key or "its own"
end

-- The mouse moves on to a button.
function point_at(button)
    hovered = button
    navigating = false
    fire("WBP_BaseButton_C:BP_OnHovered", button)
end

-- The mouse moves off a button, on to nothing.
function point_away(button)
    hovered = nil
    fire("WBP_BaseButton_C:BP_OnUnhovered", button)
end

-- Focus moves on to a button, as from a controller or an arrow key. The game counts that as
-- hovering it too.
function move_to(button)
    focused, hovered = button, button
    navigating = true
    fire("WBP_BaseButton_C:BP_OnFocusReceived", button)
    fire("WBP_BaseButton_C:BP_OnHovered", button)
end

-- The player presses the overview's Builds button. `buttons` counts only what that opens.
function open_builds()
    local before = #buttons
    show_overview()
    while #buttons > before do
        table.remove(buttons)
    end
    click("Builds")
end

-- Types into the open name field; the game then checks what was typed.
function type_name(name)
    local label = open_window.GearSetEditableName
    label.GearSetEditableName.text = name
    fire("Label_C:ValidateNewSetID", label)
end

function typed()
    return open_window.GearSetEditableName.GearSetEditableName.text
end

local function set_window()
    local window = fake_widget("WBP_PassiveEffectsSetManagementModal_C")
    local title = text_block("WBP_HeadingText_C")
    local holder = fake_widget("SizeBox")
    holder.SetContent = function(_, child)
        holder.children = { child }
    end
    local tiles = fake_widget("CommonTileView")
    holder:AddChild(tiles)
    window.PassiveEffectsSetTitle = title
    window.PassiveEffectsSetsTileView = tiles
    window.PassiveEffectsSetCount = fake_widget("CommonTextBlock")
    window.PassiveEffectsSetMaxCount = fake_widget("CommonTextBlock")
    window.ModalSizeBox = fake_widget("SizeBox")
    window.ModalSizeBox.SetRenderTranslation = function(_, translation)
        window.translation = translation
    end
    window.BackButton = borrowed_button()
    -- Back's own handler only closes its window.
    window.BackButton.OnButtonBaseClicked = event({ function() end })
    window.BackTextBlock = text_block("WBP_WrappingText_C")
    window.BackTextBlock.text = "Back"
    window.BackActionBinding = key_prompt()
    window.BackButton.parts = { window.BackActionBinding, window.BackTextBlock }
    -- Laid out as in the game: Back and the Select hint share an overlay at the foot.
    local foot = fake_widget("Overlay")
    foot:AddChild(window.BackButton)
    local hint = fake_widget("WBP_TextualInputActionBinding_C")
    hint.SetVisibility = function(_, visibility)
        hint.visibility = visibility
    end
    window.SelectActionBinding = hint
    foot:AddChild(hint)
    window.DeactivateWidget = function()
        window.active = false
    end
    window.ActivateWidget = function()
        window.active = true
        open_window = window
    end
    window.IsActivated = function()
        return window.active
    end
    window.HasFocusedDescendants = function()
        return focused ~= nil
    end
    window.parts = { title, window.PassiveEffectsSetCount, window.PassiveEffectsSetMaxCount, holder, foot }
    return window
end

local menu = {
    IsActivated = function()
        return menu_open
    end,
    CurrentActiveWidget = page,
}

costs = { Dodger = 1, AutoShell = 10, Big = 9 }
learnt = { Dodger = true, AutoShell = true, Big = true, Fresh = false }
-- Who is in the party, in order, and what is carried besides gear, as { id, amount }.
active = { "Sciel", "Lune" }
carried = {
    { "UpgradeMaterial_Level2", 7 },
    { "Consumable_LuminaPoint", 3 },
    { "UpgradeMaterial_Level1", 20 },
    { "Gold", 500 },
}

-- A material an upgrade takes, and how many.
function upgrade_material(grade, count)
    return {
        ItemRow_2_DF0E8C7D4EBE3B8F0568C5945DD8EC54 = { RowName = FName("UpgradeMaterial_Level" .. grade) },
        ItemQuantity_5_8DE05F14476588F8EE06A2B6EC3B2BC8 = count,
    }
end

-- What the upgrade into a level takes: the grade by the level's tier, and a number that
-- changes from each level to the next.
local function upgrade_price(reached)
    local grade = 1
    while tiers[grade] and reached > tiers[grade] do
        grade = grade + 1
    end
    return upgrade_material(grade, reached % 3 + 1)
end

local TOP = 33
-- What the game says the next upgrade takes, where that is not what its table has.
next_cost = nil

-- A game map keyed by name, holding what `entries` gives when asked. As in the game, a key
-- is found in any case of letter, and asking for one that is not there is an error.
local function name_map(entries)
    local function search(key)
        local wanted = key:ToString():lower()
        for id, value in pairs(entries()) do
            if id:lower() == wanted then
                return value
            end
        end
    end
    return {
        Contains = function(_, key)
            return search(key) ~= nil
        end,
        Find = function(_, key)
            return wrap(assert(search(key), "the map has no such key"))
        end,
    }
end

local upgrade_system = {
    ItemInstances = name_map(function()
        local held = {}
        for _, id in ipairs(owned) do
            held[id] = item(id)
        end
        return held
    end),
    GetItemInstanceUpgradeCost = function(_, item, out)
        if item.CurrentLevel < TOP then
            out[1] = wrap(next_cost or upgrade_price(item.CurrentLevel + 1))
        end
    end,
}

-- The game's table of what the upgrade into each level takes.
local upgrade_table = {
    IsValid = function()
        return true
    end,
    FindRow = function(_, name)
        local reached = tonumber(name)
        if reached <= TOP then
            return { ItemQuantity_5_9E027B1A4E53590DB7121089D9DC303E = upgrade_price(reached) }
        end
    end,
}

local instance = {
    InventorySystem = upgrade_system,
    CharactersCollection = name_map(function()
        return { Lune = lune, Sciel = sciel }
    end),
    CurrentParty = array(function()
        local slots_taken = {}
        for i, id in ipairs(active) do
            slots_taken[i] = { CharacterHardcodedName_2_2A63D4C5433428900D69748563F50580 = FName(id) }
        end
        return slots_taken
    end),
    Inventory = array(function()
        local stacks = {}
        for i, stack in ipairs(carried) do
            local id, amount = table.unpack(stack)
            stacks[i] = {
                StacksAmount_2_9F82380C4167D3E4C37234817EF904DC = amount,
                ItemStaticData_9_59CF465348F5D7696BDFE68CB4071486 = {
                    Item_HardcodedName_90_C7F763B74AAB28EF890A66854D7D95AA = FName(id),
                    Item_DisplayName_89_41C0C54E4A55598869C84CA3B5B5DECA = text(display_names[id] or id),
                },
            }
        end
        return stacks
    end),
    SharedPassiveEffectProgression = {
        ForEach = function(_, visit)
            for id, mastered in pairs(learnt) do
                local row = { IsLearnt_9_2561000E49D90653437DE9A45BE2A86D = mastered }
                visit(wrap(FName(id)), wrap(row))
            end
        end,
    },
}
-- ECommonInputType: 0 is mouse and keyboard, 1 a controller.
input_type = 0
FindFirstOf = function(class)
    if class == "CommonInputSubsystem" then
        return {
            GetCurrentInputType = function()
                return input_type
            end,
        }
    end
    return instance
end
FText = function(text)
    return text
end
StaticConstructObject = function(class)
    return fake_widget(class:match("%.(%w+)$"))
end
LoadAsset = function() end
-- What the game's toast cards have been told to say.
toasts = {}
local function toast_card(class)
    local card = fake_widget(class)
    card.Init = function(_, text)
        toasts[#toasts + 1] = text
    end
    card.AddToViewport = function(_, depth)
        toast_seconds, toast_depth = card.Duration, depth
    end
    card.SetAnchorsInViewport = function(_, anchors)
        toast_anchor = anchors.Minimum
    end
    card.SetPositionInViewport = function()
        -- The engine moves the anchors back to the top left when a position is set.
        toast_anchor = { X = 0, Y = 0 }
    end
    return card
end
-- A confirmation window that is never shown, lending its hold button: the key and its
-- ring, then the text, inside the button.
local function spare_confirmation()
    local window = fake_widget("WBP_ModalPopup_C")
    local button = borrowed_button()
    local binding = fake_widget("WBP_InputActionBinding_C")
    binding.SetupInputBindingParametersFromExternal = function(_, _, action)
        binding.action = action.RowName:ToString()
    end
    binding.SetRadialProgress = function(_, progress)
        binding.progress = progress
    end
    local text = text_block("WBP_WrappingText_C")
    text.text = "Confirm"
    button.parts = { binding, text }
    window.HoldConfirmButton = button
    window.HoldConfirmActionBinding, window.HoldConfirmTextBlock = binding, text
    hold_button = button
    return window
end

local library = {
    Create = function(_, _, class)
        if class == "WBP_ToastCard_C" then
            return toast_card(class)
        end
        if class == "WBP_WrappingText_C" then
            local note = text_block(class)
            note.SetStyle = function(_, style)
                note.style = style
            end
            notes[#notes + 1] = note
            return note
        end
        if class == "WBP_ModalPopup_C" then
            return spare_confirmation()
        end
        if class == "WBP_PassiveEffectsSetElement_C" then
            return element()
        end
        if class == "WBP_OpenPassiveEffectsSetModalButton_C" then
            return sets_button()
        end
        if class == "WBP_PassiveEffectsSetCreateModal_C" then
            return name_window()
        end
        return set_window()
    end,
}

notes = {}
-- False once the player has moved the mouse.
navigating = true
-- The game's enumerations, as the names it shows for their values.
local function enum(...)
    local names = { [0] = (...), select(2, ...) }
    names.IsValid = function()
        return true
    end
    return names
end

-- stylua: ignore
enums = {
    ["/Game/jRPGTemplate/Enumerations/E_jRPG_StatType.E_jRPG_StatType"] =
        enum("Invalid", "MaxHP", "MaxAP", "PhysicalAttack", "MagicalAttack", "Accuracy",
            "PhysicalDefense", "MagicalDefense", "Speed", "CriticalRate", "Mastery"),
    ["/Game/Gameplay/CharacterData/ECharacterAttribute.ECharacterAttribute"] =
        enum("Vitality", "Strength", "Intelligence", "Agility", "Defense", "Luck"),
    ["/Game/Gameplay/Pictos/Weapons/EAttributeScalingGrade.EAttributeScalingGrade"] =
        enum("Invalid", "D", "C", "B", "A", "S"),
    ["/Game/Gameplay/ElementalTypes/EAttackType.EAttackType"] =
        enum("Invalid", "Physical", "Fire", "Ice", "Lightning", "Earth", "Dark", "Light", "Void"),
    ["/Game/jRPGTemplate/Enumerations/E_jRPG_TargetingType.E_jRPG_TargetingType"] =
        enum("OnlySelf", "SingleEnemyAlive", "SingleAllyAlive", "AllEnemies"),
    ["/Game/Gameplay/Battle/UniqueMechanics/TransformMasks/E_Transform_Masks_Mechanic.E_Transform_Masks_Mechanic"] =
        enum("Invalid", "Balanced", "Heavy", "Caster", "Agile", "Almighty"),
    ["/Game/Gameplay/Battle/StanceMaelle/E_StanceType.E_StanceType"] =
        enum("Stanceless", "Offensive", "Defensive", "Virtuose"),
    ["/Game/Gameplay/Battle/Perfection/E_Perfection_Ranks.E_Perfection_Ranks"] =
        enum("Invalid", "D", "C", "B", "A", "S"),
    ["/Game/Gameplay/Battle/UniqueMechanics/Foretell/E_UniqueMechanic_Foretell_ChargeType.E_UniqueMechanic_Foretell_ChargeType"] =
        enum("Invalid", "Sun", "Moon", "Twilight"),
}

local enum_reader = {
    GetEnumeratorUserFriendlyName = function(_, names, value)
        return text(names[value] or "")
    end,
}

-- The game's helpers that the mod asks about weapons, and the part that turns the wheel.
game_objects = {
    ["/Game/Gameplay/Pictos/FL_ItemUpgradeHelpers.Default__FL_ItemUpgradeHelpers_C"] = {
        IsValid = function()
            return true
        end,
        GetWeaponQualityForUpgradeLevel = function(_, level, _, out)
            out.Quality = #tiers + 1
            for tier = #tiers, 1, -1 do
                if level <= tiers[tier] then
                    out.Quality = tier
                end
            end
        end,
        GetWeaponPassivesByUpgradeLevel = function(_, definition)
            local first = definition.Level1Lumina_37_784B3E9C481C775586D1A89DCF6D6FD4:ToString()
            local weapon = first:gsub("_First$", "")
            local found = {}
            for level, slot in pairs(unlocks) do
                found[level] = FName(weapon .. slot)
            end
            if unlocks_as == "map" then
                return enum_map(found)
            elseif unlocks_as == "table" then
                return found
            end
            local turned = {}
            for level, name in pairs(found) do
                turned[name:ToString()] = level
            end
            return turned
        end,
    },
    ["/Game/Gameplay/Battle/UniqueMechanics/TransformMasks/BP_UniqueMechanic_TransformMasks_Component" .. ".Default__BP_UniqueMechanic_TransformMasks_Component_C"] = {
        IsValid = function()
            return true
        end,
        -- Empty in the game's defaults, unlike its twin.
        BaseMaskList = array(function()
            return {}
        end),
        MaskList = array(function()
            return wheel
        end),
    },
}

StaticFindObject = function(path)
    if path:match("Default__FL_ItemUpgradeHelpers") or path:match("Default__BP_UniqueMechanic") then
        return game_objects[path]
            or {
                IsValid = function()
                    return false
                end,
            }
    end
    if path == "/Script/Engine.Default__KismetNodeHelperLibrary" then
        return enum_reader
    end
    if path:match("/E[%w_]*%.E[%w_]*$") then
        return enums[path]
            or {
                IsValid = function()
                    return false
                end,
            }
    end
    if path:match("CTS_B2_C$") then
        return "body style"
    end
    if path:match("Default__BlueprintFileUtilsBPLibrary$") then
        return {
            MakeDirectory = function(_, made, whole_path)
                assert(whole_path, "the folders above need making too")
                make_directory(made)
                list_folder(made:match("[^/\\]+$"), made)
            end,
        }
    end
    if path:match("Default__FL_UIHelpers_C") then
        return helpers
    end
    if path:match("DT_Equipment_ItemQuantityPerWeaponUpgrade$") then
        return upgrade_table
    end
    -- The game's table of every item, owned or not: no row for a name it does not have.
    if path:match("DT_jRPG_Items_Composite$") then
        return {
            IsValid = function()
                return true
            end,
            FindRow = function(_, id)
                if display_names[id] then
                    return { [DISPLAY_NAME] = text(display_names[id]) }
                end
            end,
        }
    end
    if path:match("DT_CommonUIActionComposite$") then
        return {
            FindRow = function()
                return sort_row
            end,
        }
    end
    if path:match("T_UI_HighRes_RightMouseButton$") then
        return "right mouse"
    end
    if path == "/Script/SandFall.Default__InputBlueprintHelpers" then
        return {
            IsInGamepadOrKeyboardNavigationMode = function()
                return navigating
            end,
        }
    end
    if path:match("^/Game/.*:[%w_]+$") then
        return {
            IsValid = function()
                return true
            end,
            GetAddress = function()
                return path
            end,
        }
    end
    if path:match("Default__WidgetBlueprintLibrary") then
        return library
    end
    local made = path:match("^/Game/UI/.*%.(WBP_%w+_C)$")
    if made then
        return made
    end
    if path:match("^/Script/UMG%.") then
        return path
    end
    return {
        FindRow = function(_, id)
            return {
                Name_2_10859E81431F2583F434998C9A00D4AC = text(display_names[id] or id),
                LuminaCost_15_BC10A93D48987A14F96279AC521E94CF = costs[id] or 5,
                Description_12_EEFC7EED42F5C4FA14BBD7B356617893 = text(passive_texts[id] or ""),
            }
        end,
    }
end

FindAllOf = function(class)
    if class == "BP_CharacterData_C" then
        return { sciel, lune }
    end
    if class == "WBP_GM_CharacterMenuContainer_C" then
        return { menu }
    end
    if class == "WBP_GM_TeamOverview3D_Page_C" then
        return { party_page }
    end
    if class == "WBP_GM_CharacterOverview_C" then
        return { overview }
    end
    if class:match("^WBP_") then
        return {}
    end
    local items = {}
    for i, id in ipairs(owned) do
        items[i] = item(id)
    end
    return items
end

function describe()
    local worn, equipped, sorted = {}, {}, { table.unpack(passives) }
    for _, id in pairs(pictos) do
        worn[#worn + 1] = id
    end
    for i = 0, #slots do
        if slots[i] then
            equipped[#equipped + 1] = slots[i]
        end
    end
    table.sort(worn)
    table.sort(sorted)
    return {
        weapon = weapon,
        pictos = table.concat(worn, ","),
        passives = table.concat(sorted, ","),
        skills = table.concat(equipped, ","),
    }
end

folders = {}
-- "WinGDK" in the Game Pass version.
binaries_name = "Win64"
IterateGameDirectories = function()
    local mods = { BuildManager = { Builds = folders } }
    return { Game = { Binaries = { [binaries_name] = { ue4ss = { Mods = mods } } } } }
end

-- Point the fake game's folder listing at a real folder, read afresh each time.
function list_folder(character, folder)
    folders.__absolute_path = folder:match("^(.*)[/\\][^/\\]+$")
    folders[character] = setmetatable({}, {
        __index = function(_, key)
            if key ~= "__files" then
                return nil
            end
            local files = {}
            for i, path in ipairs(scan(folder)) do
                files[i] = { __name = path:match("[^\\/]+$"), __absolute_path = path }
            end
            return files
        end,
    })
end

-- The player arrives in the world.
function start()
    hooks["/Script/Engine.PlayerController:ClientRestart"]()
    frames()
end

-- The game starts up a level.
function enter_world(level)
    world_started(wrap({
        GetFullName = function()
            return "GameStateBase /Game/Levels/" .. level .. ":PersistentLevel.GameState"
        end,
    }))
end

-- The title screen's level starts, and then the screen itself appears.
local title
function show_title()
    enter_world("UI/MainMenu/Level_MainMenu.Level_MainMenu")
    title = title or fake_widget("WBP_MM_TitleScreen_C")
    fire("WBP_MM_TitleScreen_C:BP_OnActivated", title)
end

-- The game calls a widget's function, then carries on for a few frames.
function fire(event, object)
    for path, callback in pairs(hooks) do
        if path:sub(-#event) == event then
            callback(wrap(object))
        end
    end
    frames()
end

function show_overview()
    fire("WBP_GM_CharacterOverview_C:BPI_LoadCharacter", overview)
end
