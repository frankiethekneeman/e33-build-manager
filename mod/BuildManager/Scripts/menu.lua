-- The Builds button on a character's overview and the windows behind it: the list of
-- builds, naming a new one, and confirming a deletion. The party screen has the same for
-- party builds. It all works the way the game's Lumina sets do. Each step of the way to a
-- new build replaces the last; a side trip, as to one character's choices for a party
-- build, is laid over the window it returns to.

local game = require("game")
local widgets = require("widgets")
local lookaside = require("lookaside")
local builds = require("builds")
local store = require("store")
local parties = require("parties")
local catalog = require("catalog")
local settings = require("settings")
local names = require("names")
local problems = require("problems")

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

--- Takes down the window on top, if there is one, and forgets its buttons.
local function uncover()
    if not current then
        return
    end
    for _, name in ipairs(current.buttons) do
        actions[name] = nil
    end
    local widget = current.widget
    current = current.under
    dismiss(widget)
end

--- Takes down every window of ours, for another to be put up in their place.
local function clear()
    while current do
        uncover()
    end
end

--- Leaves the builds screen, and with it what was looked up while there.
local function close()
    clear()
    lookaside.close()
end

---@alias WindowKind "list"|"name"|"delete"|"party"|"failures"|"compose"|"choose"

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
---@field foot Button? the button at the foot: Delete on "list", Edit on "party", Delete on a
--- "compose" that edits
---@field prompt KeyPrompt? the foot button's key prompt
---@field choosing boolean? "list" and "party": whether the next pick is for the foot button
---@field party Party? "compose" and "name": the party build being edited, if not a new one
---@field name string? "name": the last name typed that can be used
---@field build Build|Party? "delete": the build in question
---@field composer Window? "delete": the party build's window it was asked from, to go back to
---@field failed Action? "failures", and a "compose" opened from one: what the Failed Loads
--- banner does, to go back by
---@field picks table<string, Pick>? "compose", and "name" for a party build: what each
--- character is to wear
---@field under Window? the one this is laid over, which is returned to

--- Remembers a window that has just gone on screen, so that it can be closed.
---@param kind WindowKind
---@param character string? nil on the party screen
---@param widget WindowWidget
---@param under Window? the one it is laid over
---@return Window
local function hold(kind, character, widget, under)
    current = { kind = kind, character = character, widget = widget, buttons = {}, under = under }
    return current
end

--- What pressing one of our buttons does.
---@class Action
---@field call string "toggle", "export", or the name of one of CALLS
---@field window Window? the window the button is in; nil for one on a screen
---@field member string? "choose" and "chosen": the character being chosen for
---@field banner Banner? "choose" and "chosen": that character's in the party build
---@field pick Pick? "chosen": what they are given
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
    action.window = window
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
---@type table<"list"|"party"|"failures"|"compose"|"delete", table<"keys"|"mouse"|"controller", fun(window: Window)>>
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

DRESS.party = {
    keys = function(window)
        widgets.show_key(window.prompt, "E")
    end,
    mouse = DRESS.list.mouse,
    controller = DRESS.list.controller,
}
DRESS.failures = DRESS.party
-- A right click deletes nothing here, so the mouse is shown the key.
DRESS.compose = { keys = DRESS.list.keys, mouse = DRESS.list.keys, controller = DRESS.list.controller }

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

--- Whether the foot button can do anything from where the player is: not from a file too
--- broken to edit. Under a mouse that is the banner it is over, and otherwise the focused one.
---@param window Window
---@return boolean
local function foot_applies(window)
    if window.kind ~= "failures" then
        return true
    end
    local mouse = steering(window) == "mouse"
    for _, item in ipairs(window.items) do
        local button = item.button
        if button:IsValid() then
            if (mouse and button:IsHovered()) or (not mouse and button:HasKeyboardFocus()) then
                return item.build ~= nil
            end
        end
    end
    return true
end

--- The foot button, there only where it applies, with a key prompt to suit how the player is
--- steering.
---@param window Window
local function dress(window)
    if window.foot then
        widgets.offer(window.foot, foot_applies(window))
    end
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
        -- Before the window moves focus, so that the list is ready to follow or to stay put.
        local navigating = game.on_controller() or game.is_navigating(current.widget)
        widgets.follow_focus(current.widget, navigating)
        current.focused = focused_button(current) or current.focused
        restore_focus_soon()
        dress_soon(current)
    end
end

--- An arrow is the keyboard taking over from the mouse, which the game does not announce.
function menu.arrow_pressed()
    if current and current.focused then
        current.by_key = true
        widgets.follow_focus(current.widget, true)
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
---@param under Window? the one it is laid over
---@return Window list
local function hold_list(kind, character, widget, entries, picks, under)
    local list = hold(kind, character, widget, under)
    list.focusable = {}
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
    local navigating = game.is_navigating(screen)
    widgets.follow_focus(list.widget, navigating)
    if navigating then
        list.focused:SetFocus()
        restore_focus_soon()
    end
end

--- Puts a button with a key prompt at the foot of a window.
---@param window Window
---@param widget SetModal the window's
---@param make fun(window: SetModal): Button?, KeyPrompt? widgets.delete_prompt or edit_prompt
local function add_foot(window, widget, make)
    window.foot, window.prompt = make(widget)
    if window.foot then
        press(window, window.foot, { call = "foot" })
        dress_soon(window)
    end
end

--- Lets the builds in a list be picked out for its foot button, by that button or a right
--- click.
---@param list Window
---@param widget SetModal the list's window
---@param entries Banner[] its banners
---@param builds (Build|Party)[] what is on each of the first of them
---@param make fun(window: SetModal): Button?, KeyPrompt? makes the foot button
local function offer_foot(list, widget, entries, builds, make)
    list.items = {}
    for position, entry in ipairs(entries) do
        list.items[position] = { button = entry.BaseButton, build = builds[position] }
    end
    -- Not every banner need have one.
    if next(builds) then
        add_foot(list, widget, make)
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
    widgets.navigate(entries)
    focus_for_keys(overview, list)
    offer_foot(list, widget, entries, usable, widgets.delete_prompt)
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
    widgets.navigate(entries)
    focus_for_keys(page, list)
    offer_foot(list, widget, entries, usable, widgets.edit_prompt)
end

--- Swaps the list for what is wrong with the files it does not offer.
---@param screen UserWidget
---@param character string? nil on the party screen
---@param action Action the banner's, with the title, failures and total
local function show_failures(screen, character, action)
    clear()
    local widget, entries = widgets.failures(screen, action.title, action.total, action.failures)
    -- A party build whose file can be read is edited from here.
    local leads, broken = {}, {}
    for position, failure in ipairs(action.failures) do
        if failure.party then
            broken[position] = failure.party
            leads[position] = { call = "pick", build = failure.party }
        end
    end
    local window = hold_list("failures", character, widget, entries, leads)
    window.title, window.failed = action.title, action
    press(window, widget.BackButton, { call = "back" })
    widgets.navigate(entries, 1)
    focus_for_keys(screen, window)
    offer_foot(window, widget, entries, broken, widgets.edit_prompt)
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

--- Takes down the window on top and goes back to the one it was laid over.
local function step_back()
    uncover()
    local window = current
    local screen = window and screen_of(window.character)
    if window and screen then
        focus_for_keys(screen, window)
    end
end

--- What a character is given in a party build.
---@class Pick
---@field label string what the party build's window says of it
---@field build string? a saved build's name; nil for what they have on
---@field cost integer? the saved build's Lumina points
---@field absent boolean? whether they are left out of it

---@type Pick
local AS_WORN = { label = "Current" }
---@type Pick
local LEFT_OUT = { label = "Not in this party build", absent = true }

---@param picks table<string, Pick>
---@return PartyMember[] members those in the party build
local function members_of(picks)
    local members = {}
    for _, member in ipairs(game.list_roster()) do
        local pick = picks[member.id]
        if not pick.absent then
            members[#members + 1] = { character = member.id, build = pick.build }
        end
    end
    return members
end

---@param party Party
---@return table<string, Pick> picks what each character is given in it
local function picks_of(party)
    local picks = {}
    for _, member in ipairs(game.list_roster()) do
        picks[member.id] = LEFT_OUT
    end
    for _, member in ipairs(parties.members(party.path)) do
        picks[member.character] = { label = member.build, build = member.build }
    end
    return picks
end

--- Opens the window that puts a party build together, new or being edited.
---@param page PartyPage
---@param chosen table<string, Pick>? what each is to start with; everyone in what they have
--- on unless given
---@param party Party? the one being edited
---@param failed Action? the Failed Loads banner's, if it is edited from there
local function show_composer(page, chosen, party, failed)
    clear()
    local roster = game.list_roster()
    local entries, leads, picks = {}, {}, {}
    for position, member in ipairs(roster) do
        picks[member.id] = chosen and chosen[member.id] or AS_WORN
        entries[position] = widgets.entry(page, member.id .. ": " .. picks[member.id].label)
        leads[position] = { call = "choose", member = member.id, banner = entries[position] }
    end
    local title = party and "Edit " .. party.name or "New Party Build"
    local widget = widgets.popup(page, title, #members_of(picks), #roster, entries)
    local composer = hold_list("compose", nil, widget, entries, leads)
    composer.picks, composer.party, composer.failed = picks, party, failed
    press(composer, widget.BackButton, { call = "back" })
    widgets.navigate(entries)
    local save = widgets.save_button(widget)
    if save then
        press(composer, save, { call = "name" })
    end
    focus_for_keys(page, composer)
    if party then
        add_foot(composer, widget, widgets.delete_prompt)
    end
end

--- Lays one character's choices over the party build.
---@param page PartyPage
---@param composer Window the party build's
---@param action Action their banner's
local function show_choices(page, composer, action)
    local member = assert(action.member)
    composer.focused = action.banner.BaseButton
    local freed = {}
    for _, other in ipairs(game.list_roster()) do
        freed[other.id] = true
    end
    local usable = builds.list(member, freed)
    -- Editing makes no new builds, so it has no use for what is on now.
    local options = composer.party and { LEFT_OUT } or { AS_WORN, LEFT_OUT }
    for _, build in ipairs(usable) do
        options[#options + 1] = { label = build.name, build = build.name, cost = build.cost }
    end
    local entries, leads = {}, {}
    for position, pick in ipairs(options) do
        entries[position] = widgets.entry(page, pick.label, pick.cost)
        leads[position] = { call = "chosen", member = member, banner = action.banner, pick = pick }
    end
    local widget = widgets.popup(page, member, #usable, #usable, entries, 1)
    local list = hold_list("choose", nil, widget, entries, leads, composer)
    press(list, widget.BackButton, { call = "back" })
    widgets.navigate(entries)
    focus_for_keys(page, list)
end

--- Opens the window that names a new build.
---@param screen CharacterOverview|PartyPage
---@param character string? nil for a party build
---@param picks table<string, Pick>? a party build's: what each character is to wear
local function ask_name(screen, character, picks)
    -- The window needs a character to show, though for a party build it shows nothing of theirs.
    local shown = character or game.list_party()[1]
    local data = assert(game.find_character(shown), shown .. " was not found")
    clear()
    local window = hold("name", character, widgets.name_window(screen))
    window.picks = picks
    local naming = window.widget --[[@as CreateModal]]
    press(window, naming.ConfirmButton, { call = "save" })
    press(window, naming.CancelButton, { call = "back" })
    if character then
        window.name = store.free_name(character)
    else
        local members = members_of(assert(picks, "a party build is named for its members"))
        window.name = store.free_party_name(members)
    end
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
        refusal = store.party_refusal(typed, members_of(window.picks))
    end
    if refusal then
        widgets.set_name(naming, window.name)
        widgets.toast(naming, problems.describe(refusal))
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
    local question = "Delete " .. names.quoted(build.name)
    if character then
        -- A build in Everyone is one file, so it goes from every character's list.
        return "Delete build", question .. (build.shared and " for every character" or "") .. "?"
    end
    local whose = {}
    for _, own in
        ipairs(store.party_builds(build --[[@as Party]]))
    do
        if whose[#whose] ~= own.character then
            whose[#whose + 1] = own.character
        end
    end
    question = question .. "?"
    if #whose > 0 then
        local listed = table.remove(whose)
        if #whose > 0 then
            listed = table.concat(whose, ", ") .. " and " .. listed
        end
        question = string.format(
            "%s This also deletes each character's own build called %s: %s.",
            question,
            names.quoted(build.name),
            listed
        )
    end
    return "Delete party build", question
end

--- Opens the confirmation for deleting a build.
---@param screen CharacterOverview|PartyPage
---@param character string? whose list it was chosen from; nil for a party build
---@param build Build|Party
---@param by_key boolean? whether a key asked for this, whatever the mouse did last
---@param composer Window? the party build's window it was asked from
local function ask_delete(screen, character, build, by_key, composer)
    clear()
    local title, question = word_delete(character, build)
    local window = hold("delete", character, widgets.confirm_window(screen, title, question, "Delete"))
    window.build, window.composer = build, composer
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
    local page, composer = game.find_party_page(), window.composer
    if not accepted and composer and page and not current then
        show_composer(page, composer.picks, composer.party, composer.failed)
    else
        reopen(window.character)
    end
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

--- Does with a build what the list's foot button does: asks to delete a character's, or
--- opens a party build for editing.
---@param list Window
---@param screen CharacterOverview|PartyPage
---@param build Build|Party
---@param by_key boolean? whether a key asked for this
local function act_on(list, screen, build, by_key)
    if not list.character then
        local party = build --[[@as Party]]
        show_composer(screen --[[@as PartyPage]], picks_of(party), party, list.failed)
    else
        ask_delete(screen, list.character, build, by_key)
    end
end

--- A right click on a build is the same as the foot button.
function menu.right_clicked()
    local list = current
    if not (list and list.items) then
        return
    end
    local build = hovered_build(list)
    local screen = screen_of(list.character)
    if build and screen then
        act_on(list, screen, build)
    end
end

--- The foot button has been pressed. On a list it acts on the highlighted build, or with
--- none, as after clicking the prompt, asks which. On a party build being edited it asks to
--- delete that.
---@param window Window
---@param screen CharacterOverview|PartyPage
local function foot_pressed(window, screen)
    -- With the mouse elsewhere, it was the key that pressed the prompt.
    local by_key = not window.foot:IsHovered()
    if window.kind == "compose" then
        ask_delete(screen, nil, window.party, by_key, window)
        return
    end
    -- Its key still arrives while the button is away.
    if not foot_applies(window) then
        return
    end
    local build = hovered_build(window) or focused_build(window)
    if build and not window.choosing then
        act_on(window, screen, build, by_key)
        return
    end
    window.choosing = not window.choosing
    local listing = window.widget --[[@as SetModal]]
    local heading = assert(window.title, "the list has no heading")
    local question = window.character and "Delete which build?" or "Edit which party build?"
    widgets.set_title(listing, window.choosing and question or heading)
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
        -- The game calls whatever a key or controller focuses hovered too.
        widgets.follow_focus(window.widget, steering(window) ~= "mouse")
        dress_soon(window)
    end
end

--- Focus has moved, or the mouse has left a button, so the foot button may no longer suit
--- where the player is.
function menu.moved()
    if current and current.foot then
        dress_soon(current)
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

--- Opens what came before a window that has gone: the party build a name was asked for,
--- the Failed Loads a party build was edited from, or else the list.
---@param window Window
local function go_back(window)
    local page = game.find_party_page()
    local clear = page and not current
    if window.kind == "name" and window.picks then
        if clear then
            show_composer(page --[[@as PartyPage]], window.picks)
        end
    elseif window.kind == "compose" and window.failed then
        if clear then
            show_failures(page --[[@as PartyPage]], nil, window.failed)
        end
    else
        reopen(window.character)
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
    if window.under then
        step_back()
        return
    end
    -- Closing what is wrong, or a party build, goes back a step, as its own button does.
    if window.kind == "failures" or window.kind == "compose" or (window.kind == "name" and window.picks) then
        clear()
        ExecuteInGameThreadAfterFrames(SETTLE, function()
            go_back(window)
        end)
    else
        close()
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
    lookaside.open()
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
    -- Nothing was put up, so there is no screen for what was found to last as long as.
    lookaside.close()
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
    if window.under then
        step_back()
        return
    end
    clear()
    go_back(window)
end

function CALLS.failures(window, screen, action)
    show_failures(screen, window.character, action)
end

function CALLS.new(window, screen)
    if window.character then
        ask_name(screen, window.character)
    else
        show_composer(screen --[[@as PartyPage]])
    end
end

function CALLS.choose(window, screen, action)
    show_choices(screen --[[@as PartyPage]], window, action)
end

function CALLS.chosen(window, _, action)
    local composer = assert(window.under)
    composer.picks[action.member] = action.pick
    widgets.set_label(action.banner, action.member .. ": " .. action.pick.label)
    widgets.set_count(composer.widget --[[@as SetModal]], #members_of(composer.picks))
    step_back()
end

--- Saves the party build being edited, or moves on to naming a new one, if the characters
--- chosen can make one up.
function CALLS.name(window, screen)
    local members = members_of(window.picks)
    local problem = store.party_problem(members)
    if problem then
        widgets.toast(window.widget, problems.describe(problem))
    elseif window.party then
        store.update_party(window.party, members)
        clear()
        reopen(nil)
    else
        ask_name(screen, nil, window.picks)
    end
end

function CALLS.pick(window, screen, action)
    if window.choosing then
        act_on(window, screen, action.build)
        return
    end
    -- What failed to load can be picked for editing, never to be worn.
    if window.kind == "failures" then
        return
    end
    close()
    if window.character then
        builds.use(window.character, action.build.path)
    else
        parties.use(action.build.path)
        require("refresh")()
    end
end

function CALLS.foot(window, screen)
    foot_pressed(window, screen)
end

function CALLS.save(window)
    if not accept_name(window) then
        return
    end
    if window.character then
        store.save(window.character, window.name)
    else
        store.save_party(window.name, members_of(window.picks))
    end
    clear()
    reopen(window.character)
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
    -- A window that has another laid over it is out of play, wherever focus may be.
    if not action or (action.window and action.window ~= current) then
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
