extends RefCounted
## The one top-right X every card the player can dismiss wears. InGameModal builds it into its
## heading row; a card built another way (Main's card, the celebration, the award letter) pins
## it to its corner with pin(). The X only runs what the card's own dismiss already does.
const UiTokens = preload("res://presentation/ui_tokens.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const ICON = preload("res://assets/ui/social/x.svg")
const CREAM := UiTokens.CREAM
## The node name every card's X carries; the shared-paths test looks for it.
const NODE_NAME := "ModalClose"

## A quiet chip, visible without competing with the card's main action.
static func make(on_press: Callable) -> Button:
	var button := Button.new()
	button.name = NODE_NAME
	button.icon = ICON
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 18)
	button.tooltip_text = "Close"
	button.accessibility_name = "Close"
	button.custom_minimum_size = Vector2(48, 48)
	button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var chip := ThemeRules.rounded(Color("2a5952") if state == "normal" else Color("356a62"), 12)
		if state == "focus": chip = ThemeRules.rounded(Color.TRANSPARENT, 12, CREAM)
		button.add_theme_stylebox_override(state, chip)
		button.add_theme_color_override("icon_" + state + "_color", CREAM)
	button.pressed.connect(on_press)
	return button

## Pins the X to `card`'s top-right corner, over whatever it holds. The card is a container, so the
## X rides on a full-size layer (a plain Control parent works too) that lets taps through everywhere but the X.
static func pin(card: Control, on_press: Callable, inset: float = 10.0) -> Button:
	var layer := Control.new()
	layer.name = "ModalCloseLayer"
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.add_child(layer)
	var button := make(on_press)
	button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	button.offset_left = -48.0 - inset
	button.offset_right = -inset
	button.offset_top = inset
	button.offset_bottom = inset + 48.0
	layer.add_child(button)
	return button
