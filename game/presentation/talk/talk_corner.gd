extends RefCounted
## The top right corner of everything that holds the level, a talk and a scene alike: Pause, and Skip left of it. A scene has
## no Pause, and its Skip still stands where a talk's does, so it never jumps when one goes on into the other.
const Actions = preload("res://presentation/action_buttons.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const EDGE := 24.0
const TOP := 20.0
const TALL := 50.0
const LEAST := 124.0
const GAP := 14.0

static func skip(callback: Callable) -> Button:
	var button := Button.new()
	button.text = PlayerCopy.TALK_SKIP
	button.custom_minimum_size.y = UiTokens.CARD_BUTTON_HEIGHT
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.pressed.connect(callback)
	button.set_meta("primary", false)
	ControlTheme.secondary(button)
	return button

## Stands `pause` and `skipping` in the corner of `on`; `pause` null keeps its place free.
static func stand(on: Control, pause: Button, skipping: Button) -> void:
	var held := pause if pause != null else Actions.create("pause", func() -> void: pass)
	var right := EDGE
	for button: Button in [held, skipping]:
		on.add_child(button)
		var wide := maxf(button.get_combined_minimum_size().x, LEAST)
		button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		button.offset_right = -right
		button.offset_left = -right - wide
		button.offset_top = TOP
		button.offset_bottom = TOP + TALL
		right += wide + GAP
	if pause == null: held.free()
