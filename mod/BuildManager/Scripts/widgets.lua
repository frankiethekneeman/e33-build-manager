-- The build menu, made out of the game's own windows: those for its Lumina sets, and the
-- one that asks you to confirm.

local game = require("game")
local problems = require("problems")

local SETS = "/Game/UI/Widgets/InGame_Menu/GearSets/PassiveEffectsSets/"
local HELPERS = "/Game/UI/FL_UIHelpers"
local KEYBOARD_ART = "/Game/UI/Resources/Textures/Generic/Inputs/KeyboardMouse/"
-- ESlateVisibility: seen, and not in the way of the mouse.
local SEEN = 3
-- ESlateVisibility: seen, itself no target for the mouse, though what is inside it is.
local SEEN_AROUND = 4
-- ESlateVisibility: seen, and a target for the mouse.
local CLICKABLE = 0
local MODAL = "/Game/UI/Widgets/InGame_Menu/Modal/"
-- An action whose keys, T and the right stick's click, the party screen has no use for.
local EXPORT_ACTION = "CommonUI_GameMenu_SortDropdown_ToggleDirection"
-- As the game's own hold buttons have it.
local HOLD_SECONDS, ROLLBACK_SECONDS = 1, 0.5
local ACTIONS = "/Game/UI/CommonUI/DataTables/DT_CommonUIActionComposite.DT_CommonUIActionComposite"
-- The E_ModalStandardButton the game passes, held down to confirm, to delete a Lumina set.
local DELETE_BUTTONS = 2
local LIBRARY = "/Script/UMG.Default__WidgetBlueprintLibrary"
local COLLAPSED, CENTRE, BOTTOM = 1, 2, 3
-- EHorizontalAlignment
local LEFTWARD, RIGHTWARD = 1, 3
local COLUMNS = 2
-- Where our windows are drawn, each one laid over another a step higher.
local DEPTH = 1000
-- How far a window laid over another sits from it, so that they are seen to be a stack.
local NUDGE = { X = 80, Y = 80 }
-- The game's text that wraps, the body style to give it in place of its heading one, and
-- where it sits under a banner.
local TEXT = "/Game/UI/Widgets/CommonElements/ScalingText/"
local BODY = "/Game/UI/Resources/Styles/Text/Body/CTS_B2"
local NOTE_WIDTH = 850
local NOTE_PADDING = { Left = 20, Top = 0, Right = 0, Bottom = 16 }
-- A banner stretched across a window has its points stretched too, leaving its name in the
-- left one. This brings the name in to where the banner's flat edge starts.
local WIDE_NAME_SHIFT = { X = 60, Y = 0 }
-- EDescendantScrollDestination
local TOP = 1
local TOAST = "/Game/UI/Widgets/CommonElements/ToastNotification/"
-- How long the toast holds between fading in and out. The card's own half second is too
-- short to read, the more so while the game is still loading.
local TOAST_SECONDS = 5
-- EToastNotificationTheme: the plain one.
local NEUTRAL = 1
-- EScrollWhenFocusChanges: not at all, or at once.
local NO_SCROLL, INSTANT_SCROLL = 0, 1
-- EUINavigation
local LEFT, RIGHT, UP, DOWN = 0, 1, 2, 3

local widgets = {}

--- Each of our windows' scrolling lists, by the window's name.
---@type table<string, ScrollBox>
local lists = {}

--- A new widget of one of Unreal's own classes.
--- Unchecked: the class's name says what is made, so the caller states it.
---@param class string such as "HorizontalBox"
---@param outer Widget the widget it is made inside
---@return UObject
local function make(class, outer)
    return StaticConstructObject(StaticFindObject("/Script/UMG." .. class), outer)
end

--- A widget of one of the game's own classes, which may not be loaded yet.
---@param folder string the game folder holding the class, ending in "/"
---@param name string the class's asset name
---@param owner Widget a widget of the player it is for
---@return UserWidget
local function create(folder, name, owner)
    LoadAsset(folder .. name)
    local class = StaticFindObject(folder .. name .. "." .. name .. "_C") --[[@as WidgetClass]]
    local player = owner:GetOwningPlayer()
    local library = StaticFindObject(LIBRARY) --[[@as WidgetLibrary]]
    return library:Create(player, class, player)
end

--- Makes a button's clicks reach us. The game raises its click event alike for the mouse, a
--- controller and a bound key; we bind it to an engine function that does no harm here, and
--- main.lua hooks that.
---@param button Button
local function listen(button)
    button.OnButtonBaseClicked:Add(button, "ForceLayoutPrepass")
end

---@param event Delegate one of a button's events
---@return integer count how many handlers are bound to it
local function count_bindings(event)
    return #(event:GetBindings() or {})
end

--- Borrowed widgets come with their own click handlers: a banner with no saved set behind it
--- opens Create Set. This removes them and listens instead. It is an error for a button to
--- keep one.
---@param button Button
local function unhook(button)
    local clicked = button.OnButtonBaseClicked
    local before = count_bindings(clicked)
    clicked:Clear()
    assert(before > 0 and count_bindings(clicked) == 0, "could not unhook a button from the game")
    listen(button)
end

--- Makes a button at a window's foot, or among our prompts on a screen, read as the key
--- prompt it is. It has a key of its own, so focus is kept off it, and nothing is drawn
--- behind it to suggest that focus could be there.
---@param button Button one that is on screen: before that, the game has nothing behind it
--- to reach
local function as_prompt(button)
    button:SetIsFocusable(false)
    local background = button.Background
    -- Only looks are at stake, so the window it is in carries on without.
    if background and background:IsValid() then
        background:SetVisibility(COLLAPSED)
    else
        game.log("found no background to hide on a prompt")
    end
end

--- A banner like a saved set's: a name, and a Lumina cost if it has one.
---@param owner Widget
---@param label string
---@param cost integer? Lumina points
---@return Banner entry its button is entry.BaseButton
function widgets.entry(owner, label, cost)
    local entry = create(SETS, "WBP_PassiveEffectsSetElement", owner) --[[@as Banner]]
    unhook(entry.BaseButton)
    -- A press would otherwise leave it lit as selected, which means nothing here.
    entry.BaseButton:SetIsSelectable(false)
    entry.PassiveEffectsSetName:SetText(FText(label))
    if cost then
        entry.LuminaPointCounter.LuminaPointCount:SetText(FText(tostring(cost)))
    else
        entry.LuminaPointCounter:SetVisibility(COLLAPSED)
    end
    return entry
end

---@param widget Widget
---@return string name of its class
local function class_of(widget)
    return widget:GetClass():GetFName():ToString()
end

---@param widget Widget
---@param class string a class's name
---@return Widget? found the first widget of that class, at or inside this one
local function find(widget, class)
    if class_of(widget) == class then
        return widget
    end
    -- Only panels have children; asking anything else fails.
    local holder = widget --[[@as PanelWidget]]
    local panel, count = pcall(function()
        return holder:GetChildrenCount()
    end)
    for index = 0, (panel and type(count) == "number" and count or 0) - 1 do
        local found = find(holder:GetChildAt(index), class)
        if found then
            return found
        end
    end
end

---@param block WrappingText one of the game's blocks of text, headings and button labels alike
---@param text string
local function set_text(block, text)
    block.ContentText = FText(text)
    block:UpdateText()
end

--- Replaces the first line of text found inside a widget.
---@param widget Widget
---@param label string
---@return boolean found whether there was one
local function relabel(widget, label)
    local class = widget:GetClass():GetFName():ToString()
    if class == "CommonTextBlock" then
        local block = widget --[[@as TextBlock]]
        block:SetText(FText(label))
        return true
    end
    if class == "WBP_WrappingText_C" then
        set_text(widget --[[@as WrappingText]], label)
        return true
    end
    -- Only panels have children; asking anything else fails.
    local holder = widget --[[@as PanelWidget]]
    local panel, count = pcall(function()
        return holder:GetChildrenCount()
    end)
    for index = 0, (panel and type(count) == "number" and count or 0) - 1 do
        if relabel(holder:GetChildAt(index), label) then
            return true
        end
    end
    return false
end

--- The game's Lumina Sets button, renamed. It shows the key or controller button that presses
--- it.
---@param owner Widget
---@param label string
---@return SetsOpener opener its button is opener.InnerButton
local function sets_button(owner, label)
    local opener = create(SETS, "WBP_OpenPassiveEffectsSetModalButton", owner) --[[@as SetsOpener]]
    unhook(opener.InnerButton)
    assert(relabel(opener.InnerButton.ButtonContent, label), "found no text to rename")
    return opener
end

--- Puts a button on a character's overview above the Weapon heading.
---@param overview CharacterOverview
---@param label string
---@return Widget opener what was placed
---@return Button button what is pressed
function widgets.opener(overview, label)
    local grid = overview.WBP_GM_WeaponPictosSlots:GetParent() --[[@as GridPanel]]
    local opener = sets_button(overview, label)
    local slot = grid:AddChildToGrid(opener, 0, 0)
    slot:SetHorizontalAlignment(CENTRE)
    slot:SetVerticalAlignment(BOTTOM)
    slot:SetLayer(5)
    slot:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 16 })
    return opener, opener.InnerButton
end

-- The row of our prompts on each party screen.
---@type table<string, HorizontalBox>
local rows = {}

--- Puts a widget at the bottom left of the party screen, level with the game's row of key
--- prompts, to the right of any of ours already there.
---@param page PartyPage the party screen
---@param widget Widget
---@param inset integer space before it; negative pulls it left
---@param margin integer space above and below it
local function add_to_row(page, widget, inset, margin)
    local name = page:GetFullName()
    local row = rows[name]
    if not (row and row:IsValid()) then
        -- The screen's root: past the cards' scale box and the grid holding everything.
        -- The row of prompts hangs from its bottom edge too, so these offsets hold at any
        -- size.
        local root = page.CharacterStatusGrid:GetParent():GetParent():GetParent() --[[@as Overlay]]
        row = make("HorizontalBox", root) --[[@as HorizontalBox]]
        row:SetVisibility(SEEN_AROUND)
        local slot = root:AddChildToOverlay(row)
        slot:SetHorizontalAlignment(LEFTWARD)
        slot:SetVerticalAlignment(BOTTOM)
        -- 20 is how far in Journal and Inventory sit; our buttons are taller than a
        -- prompt, so they hang a little lower to share the row's middle line.
        slot:SetPadding({ Left = 20, Top = 0, Right = 0, Bottom = -12 })
        rows[name] = row
    end
    local slot = row:AddChildToHorizontalBox(widget)
    slot:SetVerticalAlignment(CENTRE)
    -- The hold button draws wider than the room it asks for, so the gap is generous.
    slot:SetPadding({ Left = inset, Top = margin, Right = 80, Bottom = margin })
end

---@param page PartyPage the party screen
---@param label string
---@return Widget opener what was placed
---@return Button button what is pressed
function widgets.party_opener(page, label)
    local opener = sets_button(page, label)
    add_to_row(page, opener, 0, 0)
    -- Controller focus that moves on to this button cannot leave it. Its key or a click
    -- opens the list, as with the one on a character's overview.
    opener.InnerButton:SetIsFocusable(false)
    return opener, opener.InnerButton
end

--- A prompt on the party screen that acts only once held. It is a confirmation window's hold
--- button, which fills a ring round its key; that window is never shown. bind_hold gives it
--- its keys.
---@param page PartyPage the party screen
---@param label string
---@return Button button what was placed
---@return Button button the same, as what is pressed
---@return KeyPrompt binding its key prompt, with the ring that fills as the button is held
function widgets.hold_prompt(page, label)
    local spare = create(MODAL, "WBP_ModalPopup", page) --[[@as ModalPopup]]
    local button, binding = spare.HoldConfirmButton, spare.HoldConfirmActionBinding
    unhook(button)
    button:RemoveFromParent()
    -- The hold button holds its key well in from its own edge; this puts the key where the
    -- other button's would be. The margin makes it as tall as that button, so the row sits
    -- at the same height with Party Builds or without.
    add_to_row(page, button, -76, 6)
    -- A prompt like its neighbours, with its label on one line.
    as_prompt(button)
    button:SetVisibility(CLICKABLE)
    spare.HoldConfirmTextBlock.TextMaxDesiredWidth = NOTE_WIDTH
    set_text(spare.HoldConfirmTextBlock, label)
    widgets.show_prompt(binding)
    local action = {
        DataTable = StaticFindObject(ACTIONS) --[[@as ActionTable]],
        RowName = FName(EXPORT_ACTION),
    }
    binding:SetupInputBindingParametersFromExternal(FName("None"), action, nil, nil)
    return button, button, binding
end

--- Has the hold prompt's keys count only when held. The game goes by the action's row for
--- that, and copies it as it binds, so the row says so just that long: the game's own use of
--- the action stays as it was.
---@param button Button from widgets.hold_prompt
function widgets.bind_hold(button)
    local actions = StaticFindObject(ACTIONS) --[[@as ActionTable]]
    local row = actions:FindRow(EXPORT_ACTION)
    local changed = {}
    for _, info in ipairs({ row.KeyboardInputTypeInfo, row.DefaultGamepadInputTypeInfo }) do
        changed[#changed + 1] = {
            info = info,
            held = info.bActionRequiresHold,
            seconds = info.HoldTime,
            rollback = info.HoldRollbackTime,
        }
        info.bActionRequiresHold = true
        info.HoldTime, info.HoldRollbackTime = HOLD_SECONDS, ROLLBACK_SECONDS
    end
    local bound, problem = pcall(function()
        -- Only a change of action makes a new binding.
        button:SetTriggeringInputAction({ DataTable = actions, RowName = FName("None") })
        button:SetTriggeringInputAction({ DataTable = actions, RowName = FName(EXPORT_ACTION) })
    end)
    for _, was in ipairs(changed) do
        was.info.bActionRequiresHold = was.held
        was.info.HoldTime, was.info.HoldRollbackTime = was.seconds, was.rollback
    end
    assert(bound, problem)
end

---@param entries Banner[] banners, in reading order
---@param position integer
---@return Button? button the banner's there; nil if there is no such banner
local function button_at(entries, position)
    return entries[position] and entries[position].BaseButton
end

--- Says where each direction leads from each banner. An edge holds focus.
---@param entries Banner[] banners, in reading order
---@param columns integer? how many banners to a row; 2 unless given
function widgets.navigate(entries, columns)
    columns = columns or COLUMNS
    for index, entry in ipairs(entries) do
        local button, column = entry.BaseButton, (index - 1) % columns
        -- Leading to itself holds focus at an edge instead of letting it wander off.
        local left = column > 0 and button_at(entries, index - 1) or button
        local right = column < columns - 1 and button_at(entries, index + 1) or button
        button:SetNavigationRuleExplicit(LEFT, left)
        button:SetNavigationRuleExplicit(RIGHT, right)
        button:SetNavigationRuleExplicit(UP, button_at(entries, index - columns) or button)
        button:SetNavigationRuleExplicit(DOWN, button_at(entries, index + columns) or button)
    end
end

---@param window SetModal a set window
---@param title string
function widgets.set_title(window, title)
    set_text(window.PassiveEffectsSetTitle, title)
end

---@param window SetModal a set window
---@param count integer the first number of its "count / total"
function widgets.set_count(window, count)
    window.PassiveEffectsSetCount:SetText(FText(tostring(count)))
end

---@param entry Banner from widgets.entry
---@param label string
function widgets.set_label(entry, label)
    entry.PassiveEffectsSetName:SetText(FText(label))
end

---@param window ActivatableWidget
---@param depth integer its layer: a higher one draws on top
local function show(window, depth)
    window:AddToViewport(depth)
    -- Activating gives it the game's fade, and its own Back handling.
    window:ActivateWidget()
end

--- A button of ours at one side of a set window's foot, showing the key or controller button
--- that presses it.
---@param window SetModal
---@param label string what it says
---@param name string the game action whose key and button press it
---@param side integer EHorizontalAlignment
---@return Button? button nil if the window has no such foot
---@return KeyPrompt? binding the button's prompt
local function foot_button(window, label, name, side)
    -- Back is centred in an overlay, with the Select hint at its right.
    local foot = window.BackButton:GetParent()
    if not (foot and foot:IsValid() and class_of(foot) == "Overlay") then
        return game.log("found no place for the " .. label .. " prompt")
    end
    -- A second set window, never shown, lends its Back button: the same look and size.
    local spare = create(SETS, "WBP_PassiveEffectsSetManagementModal", window) --[[@as SetModal]]
    local button = spare.BackButton
    unhook(button)
    button:RemoveFromParent()
    local slot = (foot --[[@as Overlay]]):AddChildToOverlay(button)
    slot:SetHorizontalAlignment(side)
    slot:SetVerticalAlignment(CENTRE)
    local left = side == LEFTWARD
    slot:SetPadding({ Left = left and 32 or 0, Top = 0, Right = left and 0 or 32, Bottom = 0 })
    as_prompt(button)
    -- Once it is in place, so that nothing of Back's is put back afterwards.
    local action = {
        DataTable = StaticFindObject(ACTIONS) --[[@as ActionTable]],
        RowName = FName(name),
    }
    button:SetTriggeringInputAction(action)
    spare.BackActionBinding:SetupInputBindingParametersFromExternal(FName("None"), action, nil, nil)
    set_text(spare.BackTextBlock, label)
    return button, spare.BackActionBinding
end

--- Has a window's list scroll to keep the focused banner in view, or not. Keys and a
--- controller need it to; a mouse player does all of their own scrolling.
---@param window WindowWidget any of ours; one with no list is left alone
---@param follows boolean
function widgets.follow_focus(window, follows)
    local scroll = lists[window:GetFullName()]
    if scroll then
        scroll:SetScrollWhenFocusChanges(follows and INSTANT_SCROLL or NO_SCROLL)
    end
end

--- Shows a foot button, or takes it away while pressing it would do nothing.
---@param button Button
---@param offered boolean
function widgets.offer(button, offered)
    button:SetVisibility(offered and CLICKABLE or COLLAPSED)
end

--- A Delete button at the left of a set window's foot: R, or X on a controller.
---@param window SetModal
---@return Button? button nil if the window has no such foot
---@return KeyPrompt? binding the button's prompt
function widgets.delete_prompt(window)
    return foot_button(window, "Delete", "CommonUI_Navigation_Modal_Delete", LEFTWARD)
end

--- An Edit button in the same place: E, or Y on a controller, so that it is never pressed
--- out of the habit of deleting.
---@param window SetModal
---@return Button? button nil if the window has no such foot
---@return KeyPrompt? binding the button's prompt
function widgets.edit_prompt(window)
    return foot_button(window, "Edit", "CommonUI_Navigation_Modal_Update", LEFTWARD)
end

--- A Save button at the right of a set window's foot, in place of the Select hint: F, or Y on
--- a controller. The game's own action for saving has A, which picks a row here.
---@param window SetModal
---@return Button? button nil if the window has no such foot
function widgets.save_button(window)
    local button = foot_button(window, "Save", "CommonUI_GameMenu_ToggleFavorite", RIGHTWARD)
    if button then
        window.SelectActionBinding:SetVisibility(COLLAPSED)
    end
    return button
end

---@param widget Widget something that holds buttons
---@param shown boolean
function widgets.set_shown(widget, shown)
    widget:SetVisibility(shown and SEEN_AROUND or COLLAPSED)
end

---@param prompt KeyPrompt one of the game's key prompts
function widgets.hide_prompt(prompt)
    prompt:SetVisibility(COLLAPSED)
end

---@param prompt KeyPrompt
function widgets.show_prompt(prompt)
    prompt:SetVisibility(SEEN)
end

--- Has a prompt draw itself again, as the game would.
---@param prompt KeyPrompt
function widgets.redraw_prompt(prompt)
    widgets.show_prompt(prompt)
    prompt:UpdateWidget()
end

--- Shows a key on one of the game's key prompts, including where the game would show none.
---@param prompt KeyPrompt
---@param key string Unreal's name for the key
function widgets.show_key(prompt, key)
    prompt:SetVisibility(SEEN)
    prompt.GamepadIconOverlay:SetVisibility(COLLAPSED)
    prompt.KeyboardKeyOverlay:SetVisibility(SEEN)
    prompt.UniversalKeyboardKey:SetKey({ KeyName = FName(key) })
end

---@param prompt KeyPrompt
function widgets.show_right_mouse(prompt)
    local art = KEYBOARD_ART .. "HighRes/T_UI_HighRes_RightMouseButton"
    LoadAsset(art)
    prompt:SetVisibility(SEEN)
    prompt.KeyboardKeyOverlay:SetVisibility(COLLAPSED)
    prompt.GamepadIconOverlay:SetVisibility(SEEN)
    -- The prompt draws pictures, a controller's or a mouse's, in the first image here.
    local picture = assert(find(prompt.GamepadIconOverlay, "Image"), "the prompt has no picture")
    local image = picture --[[@as Image]]
    local texture = StaticFindObject(art .. ".T_UI_HighRes_RightMouseButton") --[[@as Texture]]
    image:SetBrushFromTexture(texture, false)
end

--- The game's New Lumina Set window, on screen with nothing wired to it but us.
---@param owner Widget
---@return CreateModal window
function widgets.name_window(owner)
    local window = create(SETS, "WBP_PassiveEffectsSetCreateModal", owner) --[[@as CreateModal]]
    unhook(window.ConfirmButton)
    unhook(window.CancelButton)
    show(window, DEPTH)
    as_prompt(window.ConfirmButton)
    as_prompt(window.CancelButton)
    return window
end

---@param window CreateModal from widgets.name_window
---@param name string
function widgets.set_name(window, name)
    window.GearSetEditableName:SetSetID(name, 0)
end

---@param window CreateModal from widgets.name_window
---@return string name as it stands in the field
function widgets.typed_name(window)
    return window.GearSetEditableName.GearSetEditableName:GetText():ToString()
end

--- Shows the character's Luminas in it, as the game would, and our button and name.
---@param window CreateModal from widgets.name_window
---@param data CharacterData
---@param name string the name to suggest
function widgets.fill_name_window(window, data, name)
    window:InitializeCreateModal(data)
    set_text(window.ConfirmTextBlock, "Save Build")
    widgets.set_name(window, name)
end

--- Leaves out what the window shows of one character, for naming a party build.
---@param window CreateModal from widgets.name_window
function widgets.hide_luminas(window)
    for _, part in ipairs({ window.LuminaScrollBox, window.LuminaPointCounter, window.ScrollHint }) do
        part:SetVisibility(COLLAPSED)
    end
end

--- The game's own confirmation, made by the call it uses itself. Its buttons are left to do
--- what they do; its answer is read from it.
---@param owner Widget
---@param title string
---@param message string
---@param confirm string what the button to hold says
---@return ModalPopup window
function widgets.confirm_window(owner, title, message, confirm)
    LoadAsset(HELPERS)
    ---@type MadeModal
    local made = {}
    local helpers = StaticFindObject(HELPERS .. ".Default__FL_UIHelpers_C") --[[@as UIHelpers]]
    helpers:CreateModalWindow(FText(title), FText(message), DELETE_BUTTONS, true, nil, owner, made)
    local window = made.OutputPin
    assert(window and window:IsValid(), "the game made no confirmation window")
    set_text(window.HoldConfirmTextBlock, confirm)
    return window
end

--- A set window with a scrolling area where the sets were.
---@param owner Widget
---@param title string
---@param count integer the first number of its "count / total"
---@param total integer the second
---@param layer integer? how many of our windows it is laid over; none unless given
---@return SetModal window
---@return ScrollBox scroll the empty area to fill
local function set_window(owner, title, count, total, layer)
    local window = create(SETS, "WBP_PassiveEffectsSetManagementModal", owner) --[[@as SetModal]]
    show(window, DEPTH + (layer or 0))
    if layer then
        -- Set off from the one beneath, so that there is seen to be something to go back to.
        window.ModalSizeBox:SetRenderTranslation(NUDGE)
    end
    widgets.set_title(window, title)
    widgets.set_count(window, count)
    as_prompt(window.BackButton)
    window.PassiveEffectsSetMaxCount:SetText(FText(tostring(total)))

    local holder = window.PassiveEffectsSetsTileView:GetParent() --[[@as ContentWidget]]
    local scroll = make("ScrollBox", holder) --[[@as ScrollBox]]
    holder:SetContent(scroll)
    lists[window:GetFullName()] = scroll
    return window, scroll
end

--- The set window holding these entries in place of the sets.
---@param owner Widget
---@param title string
---@param count integer how many can be used
---@param total integer how many there are
---@param entries Banner[] banners from widgets.entry
---@param layer integer? how many of our windows it is laid over; none unless given
---@return SetModal window
function widgets.popup(owner, title, count, total, entries, layer)
    local window, scroll = set_window(owner, title, count, total, layer)
    listen(window.BackButton)
    local grid = make("UniformGridPanel", scroll) --[[@as UniformGridPanel]]
    grid:SetSlotPadding({ Left = 0, Top = 4, Right = 0, Bottom = 4 })
    for index, entry in ipairs(entries) do
        grid:AddChildToUniformGrid(entry, (index - 1) // COLUMNS, (index - 1) % COLUMNS)
    end
    scroll:AddChild(grid)
    return window
end

---@param owner Widget
---@param lines string[]
---@return WrappingText note wrapping text, to go under a banner
local function note_under(owner, lines)
    local note = create(TEXT, "WBP_WrappingText", owner) --[[@as WrappingText]]
    LoadAsset(BODY)
    note:SetStyle(StaticFindObject(BODY .. ".CTS_B2_C") --[[@as WidgetClass]])
    note.TextMaxDesiredWidth = NOTE_WIDTH
    set_text(note, table.concat(lines, "\n"))
    return note
end

--- The set window listing files that cannot be used, each with what is wrong under it.
---@param owner Widget
---@param title string
---@param total integer how many files there are, usable and not
---@param failures Failure[]
---@return SetModal window
---@return Banner[] entries the banners naming the files
function widgets.failures(owner, title, total, failures)
    local window, scroll = set_window(owner, title, #failures, total)
    -- Back leads to the list this came from, so the game's own closing is taken off it.
    unhook(window.BackButton)
    -- The focused file goes to the top, which puts its reasons in view under it.
    scroll:SetNavigationDestination(TOP)
    local entries = {}
    for index, failure in ipairs(failures) do
        entries[index] = widgets.entry(owner, failure.file)
        entries[index].PassiveEffectsSetName:SetRenderTranslation(WIDE_NAME_SHIFT)
        scroll:AddChild(entries[index])
        local lines = problems.describe_all(failure.problems)
        scroll:AddChild(note_under(owner, lines)):SetPadding(NOTE_PADDING)
    end
    return window, entries
end

--- The game's toast card, at the top of the screen in the middle: it does not look like the
--- notices other mods put in the corners. It fades out and removes itself.
---@param owner Widget
---@param text string
function widgets.toast(owner, text)
    local card = create(TOAST, "WBP_ToastCard", owner) --[[@as ToastCard]]
    card.Duration = TOAST_SECONDS
    -- Above our windows, so a refusal can be read over the one it comes from.
    card:AddToViewport(1100)
    card:Init(FText(text), NEUTRAL)
    -- Position goes first: setting it moves the anchors.
    card:SetPositionInViewport({ X = 0, Y = 20 }, false)
    local top = { X = 0.5, Y = 0 }
    card:SetAnchorsInViewport({ Minimum = top, Maximum = top })
    card:SetAlignmentInViewport(top)
end

return widgets
