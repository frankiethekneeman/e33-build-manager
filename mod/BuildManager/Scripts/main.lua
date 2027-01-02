-- Connects the game's events to menu.lua. Nothing runs on a timer.

local menu = require("menu")
local release = require("release")

local TAG = "[BuildManager] "
local UI = "/Game/UI/Widgets/"
-- widgets.lua binds our buttons' click events to this.
local CLICKED = "/Script/UMG.Widget:ForceLayoutPrepass"
-- The player is in the world by now, so the menus' classes can be loaded.
local READY = "/Script/Engine.PlayerController:ClientRestart"

--- Calls into the menu, logging rather than raising what goes wrong. Call only on the game
--- thread.
--- Unchecked: whatever the engine hands the hook for that event.
---@param call string the name of one of menu's functions
---@param ... any its arguments
local function run(call, ...)
    local arguments = { ... }
    local worked, problem = pcall(function()
        menu[call](table.unpack(arguments))
    end)
    if not worked then
        print(TAG .. "stopped: " .. tostring(problem) .. "\n")
    end
end

--- Runs a menu function once the game has finished what it is doing.
--- Unchecked: as for run.
---@param call string the name of one of menu's functions
---@param argument any
local function after(call, argument)
    ExecuteInGameThreadAfterFrames(2, function()
        run(call, argument)
    end)
end

-- The game's moments that the menu answers to. Each names a widget and its function.
local EVENTS = {
    -- The overview appears, or changes character.
    { "InGame_Menu/CharacterOverview/WBP_GM_CharacterOverview", "BPI_LoadCharacter", "overview_shown" },
    { "InGame_Menu/CharacterOverview/WBP_GM_CharacterOverview", "BP_OnActivated", "overview_shown" },
    -- The party screen appears, or is left.
    { "InGame_Menu/Panel/WBP_GM_TeamOverview3D_Page", "BP_OnActivated", "party_shown" },
    { "InGame_Menu/Panel/WBP_GM_TeamOverview3D_Page", "BP_OnDeactivated", "party_left" },
    -- Back or Esc closes a set window, or the whole character menu closes.
    {
        "InGame_Menu/GearSets/PassiveEffectsSets/WBP_PassiveEffectsSetManagementModal",
        "BP_OnDeactivated",
        "window_closed",
    },
    { "InGame_Menu/Team/WBP_GM_CharacterMenuContainer", "BP_OnDeactivated", "menu_closed" },
    {
        "InGame_Menu/GearSets/PassiveEffectsSets/WBP_PassiveEffectsSetCreateModal",
        "BP_OnDeactivated",
        "window_closed",
    },
    { "InGame_Menu/Modal/WBP_ModalPopup", "BP_OnDeactivated", "window_closed" },
    -- A name has been typed for a new build.
    { "InGame_Menu/GearSets/Elements/WBP_GearSetEditableLabel", "ValidateNewSetID", "name_committed" },
}
-- These windows notice a switch between controller and keyboard, move focus and redraw
-- their prompts.
local INPUT = { "InGame_Menu/GearSets/WBP_GearSetModal", "InGame_Menu/Modal/WBP_ModalPopup" }

-- A confirmation window has been answered.
local ANSWER = { "InGame_Menu/Modal/WBP_ModalPopup", "NotifyUserResponse" }

-- The pointer has moved on to a button, in our windows or anywhere else.
local HOVER = { "CommonElements/Buttons/WBP_BaseButton", "BP_OnHovered" }
-- The same button's other ways of saying that the player has moved on to or off one.
local MOVED = { "BP_OnFocusReceived", "BP_OnUnhovered" }

local hooked = {}

--- A widget's function can only be hooked once its class is loaded, and again if it reloads.
---@param widget string the widget's asset, from the game's UI folder
---@param name string the function's name
---@param callback fun(context: Parameter, ...: Parameter)
local function hook(widget, name, callback)
    local asset = UI .. widget
    local path = asset .. "." .. widget:match("[^/]+$") .. "_C:" .. name
    LoadAsset(asset)
    local found = StaticFindObject(path)
    if not found:IsValid() then
        print(TAG .. "no such event: " .. path .. "\n")
        return
    end
    if hooked[path] ~= found:GetAddress() then
        RegisterHook(path, callback)
        hooked[path] = found:GetAddress()
    end
end

-- The title screen is a level of its own; its class loads with it, before it is shown.
RegisterInitGameStatePostHook(function(context)
    if context:get():GetFullName():find("/Level_MainMenu.", 1, true) then
        hook("MainMenu/WBP_MM_TitleScreen", "BP_OnActivated", function(screen)
            after("title_shown", screen:get())
        end)
    end
end)

--- Hooks every moment in the menus that we answer to.
local function hook_menus()
    for _, event in ipairs(EVENTS) do
        hook(event[1], event[2], function(context)
            after(event[3], context:get())
        end)
    end
    for _, window in ipairs(INPUT) do
        hook(window, "OnInputMethodChanged", function()
            -- At once: focus has to be read before the game moves it.
            run("input_changed")
        end)
    end
    hook(HOVER[1], HOVER[2], function(context)
        if menu.showing() then
            run("hovered", context:get())
        end
    end)
    for _, moment in ipairs(MOVED) do
        hook(HOVER[1], moment, function()
            if menu.showing() then
                run("moved")
            end
        end)
    end
    hook(ANSWER[1], ANSWER[2], function(context, response)
        -- At once: the window closes next.
        run("answered", context:get(), response:get())
    end)
end

assert(EngineTickAvailable, "this needs UE4SS's EngineTick hook")
RegisterHook(READY, function()
    ExecuteInGameThreadAfterFrames(1, hook_menus)
end)
-- The game calls this too, so only our buttons go further.
RegisterHook(CLICKED, function(context)
    local name = context:get():GetFullName()
    if menu.owns(name) then
        ExecuteInGameThread(function()
            run("click", name)
        end)
    end
end)
-- After the mouse, the first arrow only switches the game to keys: light the list then.
for _, arrow in ipairs({ "LEFT_ARROW", "RIGHT_ARROW", "UP_ARROW", "DOWN_ARROW" }) do
    RegisterKeyBind(Key[arrow], function()
        ExecuteInGameThread(function()
            after("arrow_pressed")
        end)
    end)
end
RegisterKeyBind(Key.RIGHT_MOUSE_BUTTON, function()
    ExecuteInGameThread(function()
        run("right_clicked")
    end)
end)
RegisterKeyBind(Key.ESCAPE, function()
    ExecuteInGameThread(function()
        -- After the game has had the key: it may answer its window itself.
        after("escape_pressed")
    end)
end)
print(TAG .. (release.version() or "(version unknown)") .. " loaded\n")
