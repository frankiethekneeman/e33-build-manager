---@meta
-- What UE4SS gives a Lua mod, as far as this one uses it. The game never loads this file:
-- it tells the language server which globals exist and what they take.

--- The root of Unreal's object system, with what every object has. Give a value the class of
--- what it is instead; this is for where the engine does not say.
---@class UObject
---@field IsValid fun(self: UObject): boolean
---@field GetFullName fun(self: UObject): string
---@field GetClass fun(self: UObject): UClass
---@field GetAddress fun(self: UObject): integer

---@class UClass
---@field GetFName fun(self: UClass): FName

--- One of the game's names, which it looks things up by.
---@class FName
---@field ToString fun(self: FName): string

--- Text as the game shows it.
---@class FText
---@field ToString fun(self: FText): string

--- A string of the engine's.
---@class FString
---@field ToString fun(self: FString): string

--- A game array. What it holds comes wrapped, as Parameters.
---@class TArray
---@field ForEach fun(self: TArray, callback: fun(index: integer, element: Parameter))

--- A game map. What it holds comes wrapped, as Parameters.
---@class TMap
---@field ForEach fun(self: TMap, callback: fun(key: Parameter, value: Parameter))
---@field Contains fun(self: TMap, key: FName): boolean
---@field Find fun(self: TMap, key: FName): Parameter it is an error for there to be none

--- A value the game hands over wrapped, unwrapped with `get`.
---@class Parameter
--- Unchecked: the engine says nothing of what is inside.
---@field get fun(self: Parameter): any

--- A game event that calls every function bound to it.
---@class Delegate
--- Unchecked: any object's function can be bound.
---@field Add fun(self: Delegate, object: UObject, name: string)
---@field Clear fun(self: Delegate)
---@field GetBindings fun(self: Delegate): Parameter[]?

--- A folder of the game's, as IterateGameDirectories gives it: the folders inside it are its
--- other fields, by name.
---@class Directory
---@field __name string
---@field __absolute_path string
---@field __files GameFile[]?
---@field [string] Directory

---@class GameFile
---@field __name string
---@field __absolute_path string

--- Unchecked: the path alone says what is found, and it may not be valid.
---@param path string
---@return UObject
function StaticFindObject(path) end

--- Unchecked: the engine makes whatever the class is.
---@param class UObject
---@param outer UObject
---@return UObject
function StaticConstructObject(class, outer) end

---@param path string
function LoadAsset(path) end

--- Unchecked: the class's name alone says what is found.
---@param class string
---@return UObject[]?
function FindAllOf(class) end

--- Unchecked: as FindAllOf.
---@param class string
---@return UObject
function FindFirstOf(class) end

---@param value string
---@return FName
function FName(value) end

---@param value string
---@return FText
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

---@return Directory
function IterateGameDirectories() end

---@type table<string, integer>
Key = {}
