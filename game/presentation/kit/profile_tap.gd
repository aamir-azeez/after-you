extends RefCounted
## A quiet button over something that shows a player (a pip, a name), so a tap opens their overview through the
## one shared path (friends_flow.gd show_profile_over). The content keeps its size and look; the caller adds the
## returned holder where the content was. A PanelContainer fits the content and the button to one rect.
const PlayerCopy = preload("res://presentation/player_copy.gd")

static func over(content: Control, tap_name: String, on_tap: Callable) -> Control:
	var holder := PanelContainer.new()
	holder.name = tap_name + "Holder"
	holder.size_flags_horizontal = content.size_flags_horizontal
	holder.size_flags_vertical = content.size_flags_vertical
	holder.mouse_filter = Control.MOUSE_FILTER_PASS
	holder.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE if content is Label else content.mouse_filter
	holder.add_child(content)
	var tap := Button.new()
	tap.name = tap_name
	tap.flat = true
	tap.focus_mode = Control.FOCUS_NONE
	tap.accessibility_name = PlayerCopy.LEADERBOARD_PLAYER_VIEW
	tap.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]: tap.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	tap.pressed.connect(on_tap)
	holder.add_child(tap)
	return holder
