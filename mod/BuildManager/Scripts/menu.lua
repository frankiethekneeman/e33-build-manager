-- The Builds button on a character's overview and the windows behind it: the list of
-- builds, naming a new one, and confirming a deletion. The party screen has a list of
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

-- A window of ours that is on screen. Its kind is "list", "name", "delete", "party" or
-- "failures", and what else it holds follows from that. One of the party screen's has no
-- character.
---@class Window
---@field kind string
---@field character string?
---@field widget UObject
---@field buttons string[]
---@field [string] any

-- Our button on each screen that has one, what each of our buttons does, and the window
-- on screen, if any.
---@type table<string, UObject>
local openers = {}
---@type table<string, table>
local actions = {}
---@type Window?
local current

-- The overview on screen and whose it is, if that is the page being looked at.
local function find_overview()
    local page, shown = game.find_open_page()
    if page and page:GetClass():GetFName():ToString() == OVERVIEW then
        return page, shown.HardcodedNameID:ToString()
    end
end

local function dismiss(widget)
    if widget:IsValid() then
        -- Deactivating first hands controller focus back to the page.
        if widget:IsActivated() then
            widget:DeactivateWidget()
        end
        widget:RemoveFromParent()
    end
end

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

-- Remembers a window that has just gone on screen, so that it can be closed.
local function hold(kind, character, widget)
    current = { kind = kind, character = character, widget = widget, buttons = {} }
    return current
end

local function press(window, button, action)
    local name = button:GetFullName()
    window.buttons[#window.buttons + 1] = name
    actions[name] = action
end

local function focused_button(list)
    for _, button in ipairs(list.focusable) do
        -- A widget the game has thrown away must not be touched.
        if button:IsValid() and button:HasKeyboardFocus() then
            return button
        end
    end
end

-- A set window moves focus to its list of saved sets when it opens and when the input
-- method changes. We replaced that list, so once it has, focus goes back to our button.
local function restore_focus_soon()
    ExecuteInGameThreadAfterFrames(SETTLE, function()
        menu.restore_focus()
    end)
end

-- Puts focus on the list if none of it has it.
function menu.restore_focus()
    local list = current
    if list and list.focused and not focused_button(list) and list.focused:IsValid() then
        list.focused:SetFocus()
    end
end

-- "controller", "keys" or "mouse". A key can ask for a window while the game still
-- counts the mouse as in use.
local function steering(window)
    if game.on_controller() then
        return "controller"
    end
    return (window.by_key or game.is_navigating(window.widget)) and "keys" or "mouse"
end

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

-- Enter and Esc need no telling, so the keyboard sees no prompt in a confirmation. The
-- mouse and a controller keep the game's own, which fills as the button is held.
function DRESS.delete.keys(window)
    widgets.hide_prompt(window.widget.HoldConfirmActionBinding)
end

function DRESS.delete.mouse(window)
    widgets.show_prompt(window.widget.HoldConfirmActionBinding)
end

function DRESS.delete.controller(window)
    widgets.redraw_prompt(window.widget.HoldConfirmActionBinding)
end

-- Key prompts to suit how the player is steering.
local function dress(window)
    local dresses = DRESS[window.kind]
    if not dresses or (window.kind == "list" and not window.prompt) then
        return
    end
    dresses[steering(window)](window)
end

-- Once the game has finished setting a window up, which would undo what we do now.
local function dress_soon(window)
    ExecuteInGameThreadAfterFrames(SETTLE, function()
        if current == window then
            dress(window)
        end
    end)
end

-- Called before the window moves focus, so this is where the player still is.
function menu.input_changed()
    if current and current.focused then
        current.focused = focused_button(current) or current.focused
        restore_focus_soon()
        dress_soon(current)
    end
end

-- An arrow is the keyboard taking over from the mouse, which the game does not announce.
function menu.arrow_pressed()
    if current and current.focused then
        current.by_key = true
        dress(current)
        menu.restore_focus()
    end
end

-- A last banner leading to what is wrong with the files that are not offered, if any.
local function offer_failures(screen, entries, picks, title, failures, total)
    if #failures > 0 then
        entries[#entries + 1] = widgets.entry(screen, string.format("Failed Loads (%d)", #failures))
        picks[#entries] = { call = "failures", title = title, failures = failures, total = total }
    end
end

-- Puts a window of banners on screen: what each does, and where the directions lead.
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

-- As the game's set window does: with the mouse, nothing is lit until a key is pressed.
local function focus_for_keys(screen, list)
    if game.is_navigating(screen) then
        list.focused:SetFocus()
        restore_focus_soon()
    end
end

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
    list.title, list.items = title, {}
    for position, entry in ipairs(entries) do
        list.items[position] = { button = entry.BaseButton, build = usable[position] }
    end
    press(list, widget.BackButton, { call = "close" })
    widgets.navigate(entries, widget.BackButton)
    focus_for_keys(overview, list)
    if #usable > 0 then
        list.delete, list.prompt = widgets.delete_prompt(widget)
    end
    if list.delete then
        press(list, list.delete, { call = "delete" })
        dress_soon(list)
    end
end

local function show_parties(page)
    local usable, failures = parties.list()
    local entries, picks = {}, {}
    for position, party in ipairs(usable) do
        entries[position] = widgets.entry(page, party.name)
        picks[position] = { call = "wear", path = party.path }
    end
    if #usable == 0 then
        entries[1] = widgets.entry(page, "No party builds to choose from")
    end
    offer_failures(page, entries, picks, "Party Failed Loads", failures, #usable + #failures)
    local widget = widgets.popup(page, "Party Builds", #usable, #usable + #failures, entries)
    local list = hold_list("party", nil, widget, entries, picks)
    press(list, widget.BackButton, { call = "close" })
    widgets.navigate(entries, widget.BackButton)
    focus_for_keys(page, list)
end

local function show_failures(screen, character, action)
    close()
    local widget, entries = widgets.failures(screen, action.title, action.total, action.failures)
    local window = hold_list("failures", character, widget, entries, {})
    press(window, widget.BackButton, { call = "back" })
    widgets.navigate(entries, widget.BackButton, 1)
    focus_for_keys(screen, window)
end

-- The screen a window of this character's belongs to, if it is still the one being looked
-- at. With no character, the party screen.
local function screen_of(character)
    if not character then
        return game.find_party_page()
    end
    local overview, shown = find_overview()
    if shown == character then
        return overview
    end
end

-- Opens the list a window came from, unless its screen has gone or a window is up.
local function reopen(character)
    local screen = screen_of(character)
    if screen and not current then
        if character then
            show_list(screen, character)
        else
            show_parties(screen)
        end
    end
end

local function ask_name(overview, character)
    close()
    local window = hold("name", character, widgets.name_window(overview))
    press(window, window.widget.ConfirmButton, { call = "save" })
    press(window, window.widget.CancelButton, { call = "back" })
    window.name = store.free_name(character)
    widgets.fill_name_window(window.widget, game.find_character(character), window.name)
end

-- Keeps the typed name if it can be used; otherwise puts the last good one back.
local function accept_name(window)
    local typed = widgets.typed_name(window.widget):match("^%s*(.-)%s*$")
    if typed == window.name then
        return true
    end
    if typed == "" or store.taken(window.character, typed) then
        widgets.set_name(window.widget, window.name)
        return false
    end
    window.name = typed
    return true
end

-- `by_key` says a key asked for this, whatever the mouse did last.
local function ask_delete(overview, character, build, by_key)
    close()
    -- A build in Everyone is one file, so it goes from every character's list.
    local whose = build.shared and " for every character" or ""
    local question = 'Delete "' .. build.name .. '"' .. whose .. "?"
    local window =
        hold("delete", character, widgets.confirm_window(overview, "Delete build", question, "Delete"))
    window.build = build
    local answers = window.widget
    window.focusable = { answers.HoldConfirmButton, answers.CancelButton }
    window.focused = answers.HoldConfirmButton
    window.by_key = by_key
    dress_soon(window)
    if by_key or game.is_navigating(overview) then
        -- So that holding Enter, which no action of the game's names, presses Delete.
        ExecuteInGameThreadAfterFrames(SETTLE, function()
            if current == window then
                window.focused:SetFocus()
            end
        end)
    end
end

local function finish_delete(window, accepted)
    dismiss(window.widget)
    if accepted then
        store.delete(window.build.path)
    end
    reopen(window.character)
end

-- One of the game's confirmations has been answered, and is about to close itself.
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

local function focused_build(list)
    for _, item in ipairs(list.items) do
        if item.build and item.button:IsValid() and item.button:HasKeyboardFocus() then
            return item.build
        end
    end
end

local function hovered_build(list)
    for _, item in ipairs(list.items) do
        if item.build and item.button:IsValid() and item.button:IsHovered() then
            return item.build
        end
    end
end

-- A right click on a build asks to delete it.
function menu.right_clicked()
    local list = current
    if not (list and list.kind == "list") then
        return
    end
    local build = hovered_build(list)
    local overview, character = find_overview()
    if build and character == list.character then
        ask_delete(overview, character, build)
    end
end

-- Delete the highlighted build. With none, as after clicking the prompt, ask which.
local function delete_pressed(window, overview)
    local build = hovered_build(window) or focused_build(window)
    if build and not window.deleting then
        -- With the mouse elsewhere, it was the key that pressed the prompt.
        return ask_delete(overview, window.character, build, not window.delete:IsHovered())
    end
    window.deleting = not window.deleting
    widgets.set_title(window.widget, window.deleting and "Delete which build?" or window.title)
end

-- Puts one of our buttons on a screen, unless it is there, and returns it.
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

-- The title screen is up: say that the mod is running, once a launch, unless told not to.
function menu.title_shown(screen)
    if not announced and screen:IsValid() and settings.loaded_toast() then
        announced = true
        widgets.toast(screen, "Build Manager loaded")
    end
end

-- The party screen always offers the catalog. Its Party Builds button is there only if the
-- player wants party builds. Asked each time the screen appears, so it can be turned off
-- and on while the game runs.
function menu.party_shown(page)
    if not page:IsValid() then
        return
    end
    -- Bound each time: a screen that has been rebuilt binds its buttons afresh by itself.
    widgets.bind_hold(add_button(page, widgets.hold_prompt, "Export Catalog", "export"))
    local wanted = settings.party_builds()
    if wanted then
        add_button(page, widgets.party_opener, "Party Builds", "toggle")
    end
    local opener = openers[page:GetFullName() .. " Party Builds"]
    if opener and opener:IsValid() then
        widgets.set_shown(opener, wanted)
    end
end

function menu.party_left()
    if current and not current.character then
        close()
    end
end

-- The mouse moving on to one of our buttons is the only sign that it has taken over.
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

-- Whether any window of ours is on screen.
function menu.showing()
    return current ~= nil
end

-- Esc cancels a confirmation, if the game has not already answered it by then.
function menu.escape_pressed()
    local window = current
    if window and window.kind == "delete" then
        current = nil
        finish_delete(window, false)
    end
end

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

-- The game has checked a name typed into one of its name fields.
function menu.name_committed(field)
    if current and current.kind == "name" then
        if field:GetFullName() == current.widget.GearSetEditableName:GetFullName() then
            accept_name(current)
        end
    end
end

function menu.menu_closed()
    close()
end

function menu.toggle()
    if current then
        return close()
    end
    local overview, character = find_overview()
    if overview then
        return show_list(overview, character)
    end
    local page = game.find_party_page()
    -- A hidden button can still be pressed by its key.
    if page and settings.party_builds() then
        return show_parties(page)
    end
end

-- Whether a widget is one of our buttons.
function menu.owns(name)
    return actions[name] ~= nil
end

-- What the buttons in our windows do. Each is given the window it was pressed in.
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

function CALLS.new(window, overview)
    ask_name(overview, window.character)
end

function CALLS.pick(window, overview, action)
    if window.deleting then
        return ask_delete(overview, window.character, action.build)
    end
    close()
    builds.use(window.character, action.build.path)
end

function CALLS.wear(_, _, action)
    close()
    parties.use(action.path)
    require("refresh")()
end

function CALLS.delete(window, overview)
    delete_pressed(window, overview)
end

function CALLS.save(window)
    if accept_name(window) then
        store.save(window.character, window.name)
        CALLS.back(window)
    end
end

-- The export prompt has been held for long enough.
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

function menu.click(name)
    local action = actions[name]
    if not action then
        return
    end
    if action.call == "toggle" then
        return menu.toggle()
    end
    if action.call == "export" then
        return export(action)
    end
    -- Any other button of ours belongs to the window on screen.
    local window = assert(current)
    local screen = screen_of(window.character)
    -- Nothing is done once the screen the window belongs to has gone.
    if not screen then
        return close()
    end
    CALLS[action.call](window, screen, action)
end

return menu
