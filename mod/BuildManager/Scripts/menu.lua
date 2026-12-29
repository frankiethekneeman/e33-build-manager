-- The Builds button on a character's overview and the windows behind it: the list of
-- builds, naming a new one, and confirming a deletion. The party screen has the same for
-- party builds. It all works the way the game's Lumina sets do.

local game = require("game")
local widgets = require("widgets")
local builds = require("builds")
local store = require("store")
local parties = require("parties")
local catalog = require("catalog")
local settings = require("settings")

local OVERVIEW = "WBP_GM_CharacterOverview_C"
-- Frames for the game to finish moving focus before it is moved back.
local SETTLE = 3
-- EModalUIResponse
local ACCEPTED = 1

local menu = {}

-- Our button on each screen that has one, what each of our buttons does, and the window
-- on screen, if any.
---@type table<string, Widget>
local openers = {}
---@type table<string, Action>
local actions = {}
---@type Window?
local current

--- The overview on screen, if that is the page being looked at.
---@return CharacterOverview? overview
---@return string? character whose it is
local function find_overview()
    local page, shown = game.find_open_page()
    if page and page:GetClass():GetFName():ToString() == OVERVIEW then
        -- The character comes with the page, and this page is an overview.
        ---@cast shown CharacterData
        ---@cast page CharacterOverview
        return page, shown.HardcodedNameID:ToString()
    end
end

---@param widget ActivatableWidget a window of ours, which may already be gone
local function dismiss(widget)
    if widget:IsValid() then
        -- Deactivating first hands controller focus back to the page.
        if widget:IsActivated() then
            widget:DeactivateWidget()
        end
        widget:RemoveFromParent()
    end
end

--- Takes down the window on screen, if there is one, and forgets its buttons.
local function close()
    if not current then
        return
    end
    for _, name in ipairs(current.buttons) do
        actions[name] = nil
    end
    local widget = current.widget
    current = nil
    dismiss(widget)
end

---@alias WindowKind "list"|"name"|"delete"|"party"|"failures"

--- One of the game's windows that we borrow.
---@alias WindowWidget SetModal|ModalPopup|CreateModal

--- A window of ours that is on screen. What it holds beyond the first four fields follows
--- from its kind.
---@class Window
---@field kind WindowKind
---@field character string? nil for one of the party screen's
---@field widget WindowWidget
---@field buttons string[] full names of the buttons given an Action while it is up
---@field focusable Button[]? every button in it that can have focus
---@field focused Button? the button that focus is given back to
---@field by_key boolean? a key is steering, though the game may not say so yet
---@field title string? "list" and "party": its heading
---@field items { button: Button, build: Build|Party? }[]? "list" and "party": each banner,
--- with the build on it
---@field delete Button? "list" and "party": the Delete button
---@field prompt KeyPrompt? "list" and "party": the Delete button's key prompt
---@field deleting boolean? "list" and "party": whether the next pick deletes
---@field name string? "name": the last name typed that can be used
---@field build Build|Party? "delete": the build in question

--- Remembers a window that has just gone on screen, so that it can be closed.
---@param kind WindowKind
---@param character string? nil on the party screen
---@param widget WindowWidget
---@return Window
local function hold(kind, character, widget)
    current = { kind = kind, character = character, widget = widget, buttons = {} }
    return current
end

--- What pressing one of our buttons does.
---@class Action
---@field call string "toggle", "export", or the name of one of CALLS
---@field build Build|Party? for "pick": the build on the banner
---@field title string? for "failures": the heading of the window it leads to
---@field failures Failure[]? for "failures"
---@field total integer? for "failures": how many files there are, usable and not
---@field ring KeyPrompt? for "export": the ring that fills as the button is held

--- Says what a button does for as long as its window is up.
---@param window Window
---@param button Button
---@param action Action
local function press(window, button, action)
    local name = button:GetFullName()
    window.buttons[#window.buttons + 1] = name
    actions[name] = action
end

---@param list Window
---@return Button? button the one of its buttons that has keyboard focus
local function focused_button(list)
    for _, button in ipairs(list.focusable) do
        -- A widget the game has thrown away must not be touched.
        if button:IsValid() and button:HasKeyboardFocus() then
            return button
        end
    end
end

--- A set window moves focus to its list of saved sets when it opens and when the input method
--- changes. We replaced that list, so once it has, focus goes back to our button.
local function restore_focus_soon()
    ExecuteInGameThreadAfterFrames(SETTLE, function()
        menu.restore_focus()
    end)
end

--- Puts focus on the list if none of it has it.
function menu.restore_focus()
    local list = current
    if list and list.focused and not focused_button(list) and list.focused:IsValid() then
        list.focused:SetFocus()
    end
end

--- A key can ask for a window while the game still counts the mouse as in use.
---@param window Window
---@return "controller"|"keys"|"mouse"
local function steering(window)
    if game.on_controller() then
        return "controller"
    end
    return (window.by_key or game.is_navigating(window.widget)) and "keys" or "mouse"
end

--- Makes a window's key prompts suit each way of steering. Only the kinds of window with
--- prompts to change are here.
---@type table<"list"|"party"|"delete", table<"keys"|"mouse"|"controller", fun(window: Window)>>
local DRESS = { list = {}, delete = {} }

function DRESS.list.keys(window)
    widgets.show_key(window.prompt, "R")
end

function DRESS.list.mouse(window)
    widgets.show_right_mouse(window.prompt)
end

function DRESS.list.controller(window)
    widgets.redraw_prompt(window.prompt)
end

DRESS.party = DRESS.list

-- Enter and Esc need no telling, so the keyboard sees no prompt in a confirmation. The
-- mouse and a controller keep the game's own, which fills as the button is held.
function DRESS.delete.keys(window)
    local modal = window.widget --[[@as ModalPopup]]
    widgets.hide_prompt(modal.HoldConfirmActionBinding)
end

function DRESS.delete.mouse(window)
    local modal = window.widget --[[@as ModalPopup]]
    widgets.show_prompt(modal.HoldConfirmActionBinding)
end

function DRESS.delete.controller(window)
    local modal = window.widget --[[@as ModalPopup]]
    widgets.redraw_prompt(modal.HoldConfirmActionBinding)
end

--- Key prompts to suit how the player is steering.
---@param window Window
local function dress(window)
    local dresses = DRESS[window.kind]
    if not dresses or (window.kind ~= "delete" and not window.prompt) then
        return
    end
    dresses[steering(window)](window)
end

--- Dresses the window once the game has finished setting it up, which would undo what we do
--- now.
---@param window Window
local function dress_soon(window)
    ExecuteInGameThreadAfterFrames(SETTLE, function()
        if current == window then
            dress(window)
        end
    end)
end

--- The player has switched between controller and keyboard. Called before the window moves
--- focus, so this is where the player still is.
function menu.input_changed()
    if current and current.focused then
        current.focused = focused_button(current) or current.focused
        restore_focus_soon()
        dress_soon(current)
    end
end

--- An arrow is the keyboard taking over from the mouse, which the game does not announce.
function menu.arrow_pressed()
    if current and current.focused then
        current.by_key = true
        dress(current)
        menu.restore_focus()
    end
end

--- Adds a last banner leading to what is wrong with the files that are not offered, if any.
---@param screen UserWidget the screen the list opens over
---@param entries Banner[] the list's banners, added to
---@param picks Action[] what each banner does, by position; added to
---@param title string of the window the banner leads to
---@param failures Failure[]
---@param total integer how many files there are, usable and not
local function offer_failures(screen, entries, picks, title, failures, total)
    if #failures > 0 then
        entries[#entries + 1] = widgets.entry(screen, string.format("Failed Loads (%d)", #failures))
        picks[#entries] = { call = "failures", title = title, failures = failures, total = total }
    end
end

--- Remembers a window of banners: what each does, and where focus can be.
---@param kind WindowKind
---@param character string? nil on the party screen
---@param widget SetModal the window, already on screen
---@param entries Banner[] its banners
---@param picks Action[] what each does, by position; a banner may have none
---@return Window list
local function hold_list(kind, character, widget, entries, picks)
    local list = hold(kind, character, widget)
    list.focusable = { widget.BackButton }
    for position, entry in ipairs(entries) do
        if picks[position] then
            press(list, entry.BaseButton, picks[position])
        end
        list.focusable[#list.focusable + 1] = entry.BaseButton
    end
    list.focused = entries[1].BaseButton
    return list
end

--- As the game's set window does: with the mouse, nothing is lit until a key is pressed.
---@param screen Widget
---@param list Window
local function focus_for_keys(screen, list)
    if game.is_navigating(screen) then
        list.focused:SetFocus()
        restore_focus_soon()
    end
end

--- Lets the builds in a list be deleted, by the Delete button or a right click.
---@param list Window
---@param widget SetModal the list's window
---@param entries Banner[] its banners
---@param builds (Build|Party)[] what is on each of the first of them
local function offer_delete(list, widget, entries, builds)
    list.items = {}
    for position, entry in ipairs(entries) do
        list.items[position] = { button = entry.BaseButton, build = builds[position] }
    end
    if #builds > 0 then
        list.delete, list.prompt = widgets.delete_prompt(widget)
    end
    if list.delete then
        press(list, list.delete, { call = "delete" })
        dress_soon(list)
    end
end

--- Opens the character's list of builds.
---@param overview CharacterOverview their overview screen
---@param character string internal name
local function show_list(overview, character)
    local usable, failures = builds.list(character)
    local entries, picks = {}, {}
    for position, build in ipairs(usable) do
        entries[position] = widgets.entry(overview, build.name, build.cost)
        picks[position] = { call = "pick", build = build }
    end
    entries[#entries + 1] = widgets.entry(overview, "New Build")
    picks[#entries] = { call = "new" }
    offer_failures(overview, entries, picks, character .. " Failed Loads", failures, #usable + #failures)
    local title = character .. " Builds"
    local widget = widgets.popup(overview, title, #usable, #usable + #failures, entries)
    local list = hold_list("list", character, widget, entries, picks)
    list.title = title
    press(list, widget.BackButton, { call = "close" })
    widgets.navigate(entries, widget.BackButton)
    focus_for_keys(overview, list)
    offer_delete(list, widget, entries, usable)
end

--- Opens the list of party builds.
---@param page PartyPage the party screen
local function show_parties(page)
    local usable, failures = parties.list()
    local entries, picks = {}, {}
    for position, party in ipairs(usable) do
        entries[position] = widgets.entry(page, party.name)
        picks[position] = { call = "pick", build = party }
    end
    entries[#entries + 1] = widgets.entry(page, "New Party Build")
    picks[#entries] = { call = "new" }
    offer_failures(page, entries, picks, "Party Failed Loads", failures, #usable + #failures)
    local title = "Party Builds"
    local widget = widgets.popup(page, title, #usable, #usable + #failures, entries)
    local list = hold_list("party", nil, widget, entries, picks)
    list.title = title
    press(list, widget.BackButton, { call = "close" })
    widgets.navigate(entries, widget.BackButton)
    focus_for_keys(page, list)
    offer_delete(list, widget, entries, usable)
end

--- Swaps the list for what is wrong with the files it does not offer.
---@param screen UserWidget
---@param character string? nil on the party screen
---@param action Action the banner's, with the title, failures and total
local function show_failures(screen, character, action)
    close()
    local widget, entries = widgets.failures(screen, action.title, action.total, action.failures)
    local window = hold_list("failures", character, widget, entries, {})
    press(window, widget.BackButton, { call = "back" })
    widgets.navigate(entries, widget.BackButton, 1)
    focus_for_keys(screen, window)
end

--- The screen a window belongs to, if it is still the one being looked at.
---@param character string? whose overview; nil for the party screen
---@return CharacterOverview|PartyPage|nil screen
local function screen_of(character)
    if not character then
        return game.find_party_page()
    end
    local overview, shown = find_overview()
    if shown == character then
        return overview
    end
end

--- Opens the list a window came from, unless its screen has gone or a window is up.
---@param character string? nil on the party screen
local function reopen(character)
    local screen = screen_of(character)
    if screen and not current then
        if character then
            ---@cast screen CharacterOverview
            show_list(screen, character)
        else
            ---@cast screen PartyPage
            show_parties(screen)
        end
    end
end

--- Opens the window that names a new build.
---@param screen CharacterOverview|PartyPage
---@param character string? nil for a party build
local function ask_name(screen, character)
    -- The window needs a character to show, though for a party build it shows nothing of theirs.
    local shown = character or game.list_party()[1]
    local data = assert(game.find_character(shown), shown .. " was not found")
    close()
    local window = hold("name", character, widgets.name_window(screen))
    local naming = window.widget --[[@as CreateModal]]
    press(window, naming.ConfirmButton, { call = "save" })
    press(window, naming.CancelButton, { call = "back" })
    window.name = character and store.free_name(character) or store.free_party_name()
    widgets.fill_name_window(naming, data, window.name)
    if not character then
        widgets.hide_luminas(naming)
    end
end

--- Keeps the typed name if it can be used; otherwise says why not, and puts the last good
--- one back.
---@param window Window the naming window
---@return boolean kept
local function accept_name(window)
    local naming = window.widget --[[@as CreateModal]]
    local typed = widgets.typed_name(naming):match("^%s*(.-)%s*$")
    if typed == window.name then
        return true
    end
    local refusal
    if window.character then
        refusal = store.refusal(window.character, typed)
    else
        refusal = store.party_refusal(typed)
    end
    if refusal then
        widgets.set_name(naming, window.name)
        widgets.toast(naming, refusal)
        return false
    end
    window.name = typed
    return true
end

--- What a confirmation says of the deletion it asks about.
---@param character string? nil for a party build
---@param build Build|Party
---@return string title
---@return string question
local function word_delete(character, build)
    local question = 'Delete "' .. build.name .. '"'
    if character then
        -- A build in Everyone is one file, so it goes from every character's list.
        return "Delete build", question .. (build.shared and " for every character" or "") .. "?"
    end
    local whose = {}
    for _, own in ipairs(store.party_builds(build.name)) do
        if whose[#whose] ~= own.character then
            whose[#whose + 1] = own.character
        end
    end
    question = question .. "?"
    if #whose > 0 then
        local names = table.remove(whose)
        if #whose > 0 then
            names = table.concat(whose, ", ") .. " and " .. names
        end
        question = string.format(
            '%s This also deletes each character\'s own build called "%s": %s.',
            question,
            build.name,
            names
        )
    end
    return "Delete party build", question
end

--- Opens the confirmation for deleting a build.
---@param screen CharacterOverview|PartyPage
---@param character string? whose list it was chosen from; nil for a party build
---@param build Build|Party
---@param by_key boolean? whether a key asked for this, whatever the mouse did last
local function ask_delete(screen, character, build, by_key)
    close()
    local title, question = word_delete(character, build)
    local window = hold("delete", character, widgets.confirm_window(screen, title, question, "Delete"))
    window.build = build
    local answers = window.widget --[[@as ModalPopup]]
    window.focusable = { answers.HoldConfirmButton, answers.CancelButton }
    window.focused = answers.HoldConfirmButton
    window.by_key = by_key
    dress_soon(window)
    if by_key or game.is_navigating(screen) then
        -- So that holding Enter, which no action of the game's names, presses Delete.
        ExecuteInGameThreadAfterFrames(SETTLE, function()
            if current == window then
                window.focused:SetFocus()
            end
        end)
    end
end

---@param window Window the confirmation
---@param accepted boolean whether to delete
local function finish_delete(window, accepted)
    dismiss(window.widget)
    if accepted then
        if window.character then
            store.delete(window.build.path)
        else
            store.delete_party(window.build --[[@as Party]])
        end
    end
    reopen(window.character)
end

--- One of the game's confirmations has been answered, and is about to close itself.
---@param widget ModalPopup the confirmation
---@param response integer EModalUIResponse
function menu.answered(widget, response)
    local window = current
    if not (window and window.kind == "delete" and widget:GetFullName() == window.widget:GetFullName()) then
        return
    end
    -- At once, so that its closing is not taken for the window being dropped.
    current = nil
    ExecuteInGameThreadAfterFrames(SETTLE, function()
        finish_delete(window, response == ACCEPTED)
    end)
end

---@param list Window a list of builds
---@return Build|Party? build the one with keyboard focus
local function focused_build(list)
    for _, item in ipairs(list.items) do
        if item.build and item.button:IsValid() and item.button:HasKeyboardFocus() then
            return item.build
        end
    end
end

---@param list Window a list of builds
---@return Build|Party? build the one under the mouse
local function hovered_build(list)
    for _, item in ipairs(list.items) do
        if item.build and item.button:IsValid() and item.button:IsHovered() then
            return item.build
        end
    end
end

--- A right click on a build asks to delete it.
function menu.right_clicked()
    local list = current
    if not (list and list.items) then
        return
    end
    local build = hovered_build(list)
    local screen = screen_of(list.character)
    if build and screen then
        ask_delete(screen, list.character, build)
    end
end

--- Deletes the highlighted build. With none, as after clicking the prompt, asks which.
---@param window Window a list of builds
---@param screen CharacterOverview|PartyPage
local function delete_pressed(window, screen)
    local build = hovered_build(window) or focused_build(window)
    if build and not window.deleting then
        -- With the mouse elsewhere, it was the key that pressed the prompt.
        ask_delete(screen, window.character, build, not window.delete:IsHovered())
        return
    end
    window.deleting = not window.deleting
    local listing = window.widget --[[@as SetModal]]
    local heading = assert(window.title, "the list has no heading")
    widgets.set_title(listing, window.deleting and "Delete which build?" or heading)
end

--- Puts one of our buttons on a screen, unless it is there.
---@param screen UserWidget
---@param place fun(screen: UserWidget, label: string): Widget, Button, KeyPrompt? makes the
--- button, returning what was placed, what is pressed, and a hold button's ring
---@param label string what it says, which also tells it apart on its screen
---@param call string what pressing it does, as menu.click understands it
---@return Widget opener what was placed
local function add_button(screen, place, label, call)
    local name = screen:GetFullName() .. " " .. label
    if not (openers[name] and openers[name]:IsValid()) then
        local frame, button, ring = place(screen, label)
        openers[name] = frame
        actions[button:GetFullName()] = { call = call, ring = ring }
    end
    return openers[name]
end

local announced = false

--- The title screen is up: say that the mod is running, once a launch, unless told not to.
---@param screen UserWidget
function menu.title_shown(screen)
    if not announced and screen:IsValid() and settings.loaded_toast() then
        announced = true
        widgets.toast(screen, "Build Manager loaded")
    end
end

--- The party screen always offers the catalog. Its Party Builds button is there only if the
--- player wants party builds. Asked each time the screen appears, so it can be turned off
--- and on while the game runs.
---@param page PartyPage
function menu.party_shown(page)
    if not page:IsValid() then
        return
    end
    -- Bound each time: a screen that has been rebuilt binds its buttons afresh by itself.
    local export_prompt = add_button(page, widgets.hold_prompt, "Export Catalog", "export") --[[@as Button]]
    widgets.bind_hold(export_prompt)
    local wanted = settings.party_builds()
    if wanted then
        add_button(page, widgets.party_opener, "Party Builds", "toggle")
    end
    local opener = openers[page:GetFullName() .. " Party Builds"]
    if opener and opener:IsValid() then
        widgets.set_shown(opener, wanted)
    end
end

--- The party screen has been left, so a window of its closes.
function menu.party_left()
    if current and not current.character then
        close()
    end
end

--- The mouse moving on to one of our buttons is the only sign that it has taken over.
---@param button Button any button the pointer moved on to
function menu.hovered(button)
    local window = current
    if not window or not button:IsHovered() then
        return
    end
    local name = button:GetFullName()
    local ours = actions[name] ~= nil
    for _, other in ipairs(window.focusable or {}) do
        ours = ours or other:GetFullName() == name
    end
    if ours then
        window.by_key = false
        dress_soon(window)
    end
end

--- Whether any window of ours is on screen.
---@return boolean
function menu.showing()
    return current ~= nil
end

--- Esc cancels a confirmation, if the game has not already answered it by then.
function menu.escape_pressed()
    local window = current
    if window and window.kind == "delete" then
        current = nil
        finish_delete(window, false)
    end
end

--- A character's overview has appeared, or changed character.
---@param overview CharacterOverview
function menu.overview_shown(overview)
    if not overview:IsValid() then
        return
    end
    add_button(overview, widgets.opener, "Builds", "toggle")
    local shown = overview.CurrentCharacterData
    if current and shown:IsValid() and shown.HardcodedNameID:ToString() ~= current.character then
        close()
    end
end

--- One of the game's windows of a kind we borrow has closed; it may or may not be ours.
---@param widget ActivatableWidget
function menu.window_closed(widget)
    -- The game's own windows close too.
    local window = current
    if not (window and widget:GetFullName() == window.widget:GetFullName()) then
        return
    end
    close()
    -- Closing what is wrong goes back to the list, as its Back does.
    if window.kind == "failures" then
        ExecuteInGameThreadAfterFrames(SETTLE, function()
            reopen(window.character)
        end)
    end
end

--- The game has checked a name typed into one of its name fields.
---@param field EditableLabel
function menu.name_committed(field)
    if current and current.kind == "name" then
        if field:GetFullName() == current.widget.GearSetEditableName:GetFullName() then
            accept_name(current)
        end
    end
end

--- The whole character menu has closed.
function menu.menu_closed()
    close()
end

--- Closes the window on screen, or else opens the list for the screen being looked at.
function menu.toggle()
    if current then
        return close()
    end
    local overview, character = find_overview()
    if overview then
        ---@cast character string
        return show_list(overview, character)
    end
    local page = game.find_party_page()
    -- A hidden button can still be pressed by its key.
    if page and settings.party_builds() then
        return show_parties(page)
    end
end

--- Whether a widget is one of our buttons.
---@param name string the widget's full name
---@return boolean
function menu.owns(name)
    return actions[name] ~= nil
end

--- What the buttons in our windows do, by their Action's call. Each is given the window it was
--- pressed in, the screen that window belongs to and the Action, and takes what it needs.
---@type table<string, fun(window: Window, screen?: CharacterOverview|PartyPage, action?: Action)>
local CALLS = {}

function CALLS.close()
    close()
end

function CALLS.back(window)
    close()
    reopen(window.character)
end

function CALLS.failures(window, screen, action)
    show_failures(screen, window.character, action)
end

function CALLS.new(window, screen)
    ask_name(screen, window.character)
end

function CALLS.pick(window, screen, action)
    if window.deleting then
        return ask_delete(screen, window.character, action.build)
    end
    close()
    if window.character then
        builds.use(window.character, action.build.path)
    else
        parties.use(action.build.path)
        require("refresh")()
    end
end

function CALLS.delete(window, screen)
    delete_pressed(window, screen)
end

function CALLS.save(window)
    if accept_name(window) then
        if window.character then
            store.save(window.character, window.name)
        else
            store.save_party(window.name)
        end
        CALLS.back(window)
    end
end

--- The export prompt has been held for long enough.
---@param prompt Action the prompt's, with its ring
local function export(prompt)
    local page = game.find_party_page()
    if not page then
        return
    end
    -- The screen stays up, so the ring is emptied for the next time.
    prompt.ring:SetRadialProgress(0)
    local saved, result = pcall(catalog.save)
    if saved then
        widgets.toast(page, "Saved " .. result .. " in the BuildManager folder")
    else
        game.log("export failed: " .. tostring(result))
        widgets.toast(page, "Export failed: see UE4SS.log")
    end
end

--- One of our buttons has been pressed.
---@param name string the button's full name
function menu.click(name)
    local action = actions[name]
    if not action then
        return
    end
    if action.call == "toggle" then
        menu.toggle()
        return
    end
    if action.call == "export" then
        export(action)
        return
    end
    -- Any other button of ours belongs to the window on screen.
    local window = assert(current)
    local screen = screen_of(window.character)
    -- Nothing is done once the screen the window belongs to has gone.
    if not screen then
        close()
        return
    end
    CALLS[action.call](window, screen, action)
end

return menu
