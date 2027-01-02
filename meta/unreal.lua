---@meta
-- Unreal's own widget classes, with only what the mod uses: add a function as it is needed.
-- They inherit as they do in the game's header dump.

---@class Widget: UObject
---@field SetVisibility fun(self: Widget, visibility: integer)
---@field GetParent fun(self: Widget): PanelWidget
---@field RemoveFromParent fun(self: Widget)
---@field SetRenderTranslation fun(self: Widget, translation: { X: number, Y: number })
---@field SetFocus fun(self: Widget)
---@field HasKeyboardFocus fun(self: Widget): boolean
---@field IsHovered fun(self: Widget): boolean
---@field SetNavigationRuleExplicit fun(self: Widget, direction: integer, to: Widget)
---@field GetOwningPlayer fun(self: Widget): PlayerController

--- A widget that holds others.
---@class PanelWidget: Widget
---@field GetChildrenCount fun(self: PanelWidget): integer
---@field GetChildAt fun(self: PanelWidget, index: integer): Widget

--- One that holds a single other.
---@class ContentWidget: PanelWidget
---@field SetContent fun(self: ContentWidget, content: Widget)

---@class GridPanel: PanelWidget
---@field AddChildToGrid fun(self: GridPanel, content: Widget, row: integer, column: integer): PanelSlot

---@class Overlay: PanelWidget
---@field AddChildToOverlay fun(self: Overlay, content: Widget): PanelSlot

---@class HorizontalBox: PanelWidget
---@field AddChildToHorizontalBox fun(self: HorizontalBox, content: Widget): PanelSlot

---@class UniformGridPanel: PanelWidget
---@field AddChildToUniformGrid fun(self: UniformGridPanel, content: Widget, row: integer, column: integer): PanelSlot
---@field SetSlotPadding fun(self: UniformGridPanel, padding: Margin)

---@class ScrollBox: PanelWidget
---@field AddChild fun(self: ScrollBox, content: Widget): PanelSlot
---@field SetScrollWhenFocusChanges fun(self: ScrollBox, how: integer)
---@field SetNavigationDestination fun(self: ScrollBox, where: integer)

--- A child's place in the widget that holds it. Which of these it has depends on the holder.
---@class PanelSlot: UObject
---@field SetHorizontalAlignment fun(self: PanelSlot, alignment: integer)
---@field SetVerticalAlignment fun(self: PanelSlot, alignment: integer)
---@field SetLayer fun(self: PanelSlot, layer: integer)
---@field SetPadding fun(self: PanelSlot, padding: Margin)

---@class Margin
---@field Left integer
---@field Top integer
---@field Right integer
---@field Bottom integer

---@class Point
---@field X number
---@field Y number

---@class Anchors
---@field Minimum Point
---@field Maximum Point

---@class TextBlock: Widget
---@field SetText fun(self: TextBlock, text: FText)

---@class EditableText: Widget
---@field GetText fun(self: EditableText): FText

---@class Image: Widget
---@field SetBrushFromTexture fun(self: Image, texture: Texture, match_size: boolean)

---@class Texture: UObject

---@class UserWidget: Widget
---@field AddToViewport fun(self: UserWidget, depth: integer)
---@field SetPositionInViewport fun(self: UserWidget, position: Point, scaled: boolean)
---@field SetAnchorsInViewport fun(self: UserWidget, anchors: Anchors)
---@field SetAlignmentInViewport fun(self: UserWidget, alignment: Point)

--- A screen or window that can be brought up and taken down.
---@class ActivatableWidget: UserWidget
---@field ActivateWidget fun(self: ActivatableWidget)
---@field DeactivateWidget fun(self: ActivatableWidget)
---@field IsActivated fun(self: ActivatableWidget): boolean

---@class ButtonBase: UserWidget
---@field SetIsFocusable fun(self: ButtonBase, focusable: boolean)
---@field SetIsSelectable fun(self: ButtonBase, selectable: boolean)
---@field SetTriggeringInputAction fun(self: ButtonBase, action: InputAction)
---@field OnButtonBaseClicked Delegate

---@class PlayerController: UObject

---@class WidgetClass: UObject

--- Unreal's file functions (BlueprintFileUtils).
---@class FileLibrary: UObject
---@field MakeDirectory fun(self: FileLibrary, path: string, tree: boolean)

--- What makes widgets (WidgetBlueprintLibrary).
---@class WidgetLibrary: UObject
---@field Create fun(self: WidgetLibrary, context: PlayerController, class: WidgetClass, player: PlayerController): UserWidget
