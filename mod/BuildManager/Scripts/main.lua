-- Connects the game's events to menu.lua. Nothing runs on a timer.

local folder = require("folder")
local menu = require("menu")

local TAG = "[BuildManager] "
local UI = "/Game/UI/Widgets/"
-- widgets.lua binds our buttons' click events to this.
local CLICKED = "/Script/UMG.Widget:ForceLayoutPrepass"
-- The player is in the world by now, so the menus' classes can be loaded.
local READY = "/Script/Engine.PlayerController:ClientRestart"

-- version.txt is the one place the version is written. It is only logged here, so failing
-- to read it must not stop the mod.
local function version()
    local read, found = pcall(function()
        local file = assert(io.open(folder.beside("version.txt"), "r"))
        local line = file:read("l")
        file:close()
        return line
    end)
    return read and found or "(version unknown)"
end

-- Call only on the game thread.
local function run(call, ...)
    local arguments = { ... }
    local worked, problem = pcall(function()
        menu[call](table.unpack(arguments))
    end)
    if not worked then
        print(TAG .. "stopped: " .. tostring(problem) .. "\n")
    end
end

-- Lets the game finish what it is doing first.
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

local hooked = {}

-- A widget's function can only be hooked once its class is loaded, and again if it reloads.
local function hook(widget, name, callback)
    local asset = UI .. widget
    local path = asset .. "." .. widget:match("[^/]+$") .. "_C:" .. name
    LoadAsset(asset)
    local found = StaticFindObject(path)
    if not found:IsValid() then
        return print(TAG .. "no such event: " .. path .. "\n")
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
print(TAG .. version() .. " loaded\n")
