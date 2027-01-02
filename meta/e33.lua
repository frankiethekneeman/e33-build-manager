---@meta
-- The game's own classes and structs, as its header dump declares them, with only what the
-- mod uses: add a field as it is needed.
--
-- A struct's field names carry generated suffixes, which are constants in the code. The
-- checker cannot follow those, so a struct lists no fields, and the code states each value's
-- type where it reads it.

--- The data object of one of the player's characters (BP_CharacterData_C).
---@class CharacterData: UObject
---@field HardcodedNameID FName internal name, such as "Lune"
---@field CharacterDefinition CharacterDefinition
---@field CurrentLevel integer
---@field LuminaMaxPointsFromLevel integer
---@field LuminaMaxPointsFromConsumables integer
---@field EquipmentInstancePerSlot TMap EquipmentSlot to Item
---@field EquippedPassiveEffects TArray FName of every passive in effect
---@field SkillGraph SkillGraph
---@field SkillGraphSystem SkillSystem
---@field EquipItemInstanceInSlot fun(self: CharacterData, slot: EquipmentSlot, item: Item)
---@field UnequipItemInstanceInSlot fun(self: CharacterData, slot: EquipmentSlot)
---@field GetManuallyEquippedPassiveEffects fun(self: CharacterData, names: Parameter[]) fills `names`
---@field TryEquipLuminaPassive fun(self: CharacterData, name: FName, successful: OutValues)
---@field UnequipLuminaPassive fun(self: CharacterData, name: FName)
---@field GetWeaponInstancePower fun(self: CharacterData, item: Weapon, total: OutValues, base: OutValues, scaling: OutValues, shares: OutValues) fills the last four

--- A table UE4SS fills in for a function's out parameter, by the parameter's name.
---@alias OutValues table<string, Parameter|number>

--- What is fixed about a character, such as their on-screen name.
---@class CharacterDefinition

--- One owned weapon or Picto (BP_ItemInstance_Gear_C).
---@class Item: UObject
---@field ItemDefinitionID FName the internal name that files use for it
---@field ItemStaticData ItemStaticData
---@field CurrentLevel integer
---@field CurrentStats TMap stat to what it adds at this level

--- A weapon among them (BP_ItemInstance_Gear_Weapon_C).
---@class Weapon: Item
---@field CurrentAttributeScaling TMap attribute to grade
---@field WeaponDefinition WeaponDefinition

--- What every copy of an item shares, such as its name and type.
---@class ItemStaticData

--- A weapon's element and passives.
---@class WeaponDefinition

--- Which slot an item is in (FFEquipmentSlot): its type and number, under generated names.
---@alias EquipmentSlot table<string, integer>

--- A character's skills (BP_CharacterSkillGraphSystem_C).
---@class SkillSystem: UObject
---@field UnlockedSkills TArray of Skill
---@field EquippedSkills TArray of Skill, by slot
---@field SkillPointsFromLeveling integer
---@field SkillPointsFromItems integer
---@field CurrentlyUsedSkillPoints integer
---@field EquipSkillAtSlot fun(self: SkillSystem, skill: Skill, index: integer)
---@field UnequipSkill fun(self: SkillSystem, skill: Skill)

--- A character's skill tree (BP_DataAsset_SkillGraph_C).
---@class SkillGraph: UObject
---@field Nodes TArray of structs, each holding a SkillNode
---@field Edges TArray of SkillEdge

---@class SkillNodeEntry

---@class SkillNode

---@class SkillEdge

--- A skill (BP_DataAsset_Skill_C).
---@class Skill: UObject
---@field NameID FName internal name
---@field Name FText
---@field Description FText
---@field APCost integer
---@field SkillType integer such as game.GRADIENT
---@field BaseElementalType integer
---@field TargetingType integer
---@field SkillComponentList TArray of SkillComponent: the parts its native class holds
---@field SkillComponents TArray of SkillDataWrapper: more parts
---@field SkillDataComponent SkillDataWrapper one more part

---@class SkillDataWrapper
---@field SkillData SkillComponent

--- A part of a skill. Its class says which mechanic it deals with, if any.
---@class SkillComponent: UObject

---@class StainsMechanic: SkillComponent
---@field OverchargeRequiredStains TMap element to count
---@field ProducedStains TMap element to count

---@class MaskMechanic: SkillComponent
---@field AnyMaskInList TArray
---@field AdvanceMeter integer

---@class ForetellMechanic: SkillComponent
---@field RequiredForetellSumOnTargets integer
---@field RequiredForetellPerTarget integer
---@field RequiredForetellSumInBattle integer
---@field NoForetellOnTargets boolean
---@field ChargeType integer

---@class PerfectionMechanic: SkillComponent
---@field OverchargeMinimumRank integer
---@field OverchargeExactRank integer

---@class StanceMechanic: SkillComponent
---@field OverchargeStances TArray
---@field CanSwitchToStances TArray

--- Monoco's wheel (BP_UniqueMechanic_TransformMasks_Component).
---@class WheelComponent: UObject
---@field MaskList TArray
---@field BaseMaskList TArray

--- A row, by name, of one of the game's tables (FDataTableRowHandle).
---@class RowHandle
---@field RowName FName

--- The game's table of every item, keyed by internal name.
---@class ItemTable: UObject
---@field FindRow fun(self: ItemTable, name: string): ItemStaticData?

---@class PassiveTable: UObject
---@field FindRow fun(self: PassiveTable, name: string): PassiveRow

--- A passive's row: its name, Lumina cost and text.
---@class PassiveRow

--- What each weapon level takes to reach.
---@class QuantityTable: UObject
---@field FindRow fun(self: QuantityTable, name: string): QuantityRow?

---@class QuantityRow

--- A material and how many of it.
---@class MaterialQuantity

---@class ActionTable: UObject
---@field FindRow fun(self: ActionTable, name: string): ActionRow

---@class ActionRow
---@field KeyboardInputTypeInfo InputTypeInfo
---@field DefaultGamepadInputTypeInfo InputTypeInfo

---@class InputTypeInfo
---@field bActionRequiresHold boolean
---@field HoldTime number
---@field HoldRollbackTime number

--- An input action, as the row that describes it.
---@class InputAction
---@field DataTable ActionTable
---@field RowName FName

---@class KeyStruct
---@field KeyName FName

--- Where the game keeps what the whole party shares (BP_jRPG_GI_Custom_C).
---@class GameInstance: UObject
---@field InventorySystem InventorySystem
---@field CharactersCollection TMap every character, by internal name
---@field SharedPassiveEffectProgression TMap passive's name to its progress
---@field CurrentParty TArray of structs
---@field Inventory TArray of InventoryEntry

---@class PartySlot

---@class PassiveProgress

---@class InventoryEntry

---@class InventorySystem: UObject
---@field ItemInstances TMap everything held, by internal name, gear among it
---@field GetItemInstanceUpgradeCost fun(self: InventorySystem, item: Item, materials: Parameter[]) fills `materials`

---@class EnumHelpers: UObject
--- Unchecked: an enumeration is only ever looked up and handed back.
---@field GetEnumeratorUserFriendlyName fun(self: EnumHelpers, enum: UObject, value: integer): FString

---@class InputHelpers: UObject
---@field IsInGamepadOrKeyboardNavigationMode fun(self: InputHelpers, widget: Widget): boolean

---@class InputSubsystem: UObject
---@field GetCurrentInputType fun(self: InputSubsystem): integer

---@class UpgradeHelpers: UObject
---@field GetWeaponQualityForUpgradeLevel fun(self: UpgradeHelpers, level: integer, context: Item, out: OutValues)
--- Unchecked: what comes back is a map in some form the engine does not promise.
---@field GetWeaponPassivesByUpgradeLevel fun(self: UpgradeHelpers, definition: WeaponDefinition, item: Weapon): any

---@class UIHelpers: UObject
---@field CreateModalWindow fun(self: UIHelpers, title: FText, message: FText, buttons: integer, hold: boolean, parent: nil, context: Widget, made: MadeModal)

--- Where the game puts the confirmation window it makes.
---@class MadeModal
---@field OutputPin ModalPopup?

--- A character's page in the character menu.
---@class CharacterPage: ActivatableWidget
---@field CurrentCharacterData CharacterData
---@field BPI_LoadCharacter fun(self: CharacterPage, data: CharacterData)

---@class CharacterOverview: CharacterPage
---@field WBP_GM_WeaponPictosSlots Widget

---@class CharacterMenu: ActivatableWidget
---@field CurrentActiveWidget CharacterPage
---@field WBP_GM_CharacterOverview CharacterOverview

--- The party screen.
---@class PartyPage: ActivatableWidget
---@field CharacterStatusGrid Widget

---@class TeamCard: UserWidget
---@field CharacterData CharacterData
---@field LoadCharacter fun(self: TeamCard, data: CharacterData)

--- The game's text that wraps, used for headings and button labels alike.
---@class WrappingText: UserWidget
---@field ContentText FText
---@field TextMaxDesiredWidth number
---@field UpdateText fun(self: WrappingText)
---@field SetStyle fun(self: WrappingText, style: WidgetClass)

--- A key or controller prompt (WBP_InputActionBinding).
---@class KeyPrompt: UserWidget
---@field GamepadIconOverlay PanelWidget
---@field KeyboardKeyOverlay Widget
---@field UniversalKeyboardKey KeyIcon
---@field UpdateWidget fun(self: KeyPrompt)
---@field SetRadialProgress fun(self: KeyPrompt, progress: number)
---@field SetupInputBindingParametersFromExternal fun(self: KeyPrompt, name: FName, action: InputAction, first: nil, second: nil)

---@class KeyIcon: UserWidget
---@field SetKey fun(self: KeyIcon, key: KeyStruct)

--- One of the game's buttons.
---@class Button: ButtonBase
---@field Background Widget the banner behind what it shows
---@field ButtonContent Widget what an opener shows

--- A banner for a saved Lumina set (WBP_PassiveEffectsSetElement).
---@class Banner: UserWidget
---@field BaseButton Button
---@field PassiveEffectsSetName TextBlock
---@field LuminaPointCounter LuminaCounter

---@class LuminaCounter: UserWidget
---@field LuminaPointCount TextBlock

--- The game's Lumina Sets button.
---@class SetsOpener: UserWidget
---@field InnerButton Button

--- The game's confirmation window (WBP_ModalPopup).
---@class ModalPopup: ActivatableWidget
---@field HoldConfirmButton Button
---@field HoldConfirmActionBinding KeyPrompt
---@field HoldConfirmTextBlock WrappingText
---@field CancelButton Button

--- The window listing saved Lumina sets.
---@class SetModal: ActivatableWidget
---@field BackButton Button
---@field BackActionBinding KeyPrompt
---@field BackTextBlock WrappingText
---@field PassiveEffectsSetTitle WrappingText
---@field PassiveEffectsSetCount TextBlock
---@field PassiveEffectsSetMaxCount TextBlock
---@field PassiveEffectsSetsTileView Widget
---@field SelectActionBinding Widget the hint at the foot's right, of what picks a set
---@field ModalSizeBox Widget the panel, without its dimming

--- The window that names a new Lumina set.
---@class CreateModal: ActivatableWidget
---@field ConfirmButton Button
---@field CancelButton Button
---@field ConfirmTextBlock WrappingText
---@field GearSetEditableName EditableLabel
---@field InitializeCreateModal fun(self: CreateModal, data: CharacterData)
---@field LuminaScrollBox ScrollBox
---@field LuminaPointCounter LuminaCounter
---@field ScrollHint UserWidget

---@class EditableLabel: UserWidget
---@field GearSetEditableName EditableText
---@field SetSetID fun(self: EditableLabel, name: string, index: integer)

---@class ToastCard: UserWidget
---@field Duration number
---@field Init fun(self: ToastCard, text: FText, theme: integer)
