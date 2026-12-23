---@meta
-- What UE4SS gives a Lua mod, as far as this one uses it. The game never loads this file:
-- it tells the language server which globals exist and what they take.

--- A game object. Its fields and functions are the game's, and unknown to us here.
---@alias UObject table<string, any>

--- A value the game hands to a hook, unwrapped with `get`.
---@class Parameter
---@field get fun(self: Parameter): any

---@param path string
---@return any
function StaticFindObject(path) end

---@param class any
---@param outer UObject
---@return any
function StaticConstructObject(class, outer) end

---@param path string
function LoadAsset(path) end

---@param class string
---@return UObject[]?
function FindAllOf(class) end

---@param class string
---@return any
function FindFirstOf(class) end

---@param value string
---@return any
function FName(value) end

---@param value string
---@return any
function FText(value) end

--- Runs `callback` after the game function at `path`.
---@param path string
---@param callback fun(context: Parameter, ...: Parameter)
function RegisterHook(path, callback) end

--- Runs `callback` after a level has set up its game state.
---@param callback fun(context: Parameter)
function RegisterInitGameStatePostHook(callback) end

---@param key integer
---@param callback fun()
function RegisterKeyBind(key, callback) end

---@param callback fun()
function ExecuteInGameThread(callback) end

---@param frames integer
---@param callback fun()
function ExecuteInGameThreadAfterFrames(frames, callback) end

--- Whether the hook that counts frames is running.
---@type boolean
EngineTickAvailable = false

--- A tree of the game's folders: each has `__name`, `__absolute_path`, `__files` and, by
--- name, the folders inside it.
---@return any
function IterateGameDirectories() end

---@type table<string, integer>
Key = {}
