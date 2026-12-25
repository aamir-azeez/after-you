extends RefCounted
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
## Shared player-facing actions. Controllers retain callbacks and availability.
const ControlTheme = preload("res://presentation/control_theme.gd")
const ICONS := {
	"play": preload("res://assets/ui/play.svg"),
	"retry": preload("res://assets/ui/retry.svg"),
	"pause": preload("res://assets/ui/pause.svg"),
	"finish": preload("res://assets/ui/finish.svg"),
	"jump": preload("res://assets/ui/jump.svg"),
	"save": preload("res://assets/ui/check.svg"),
	"back": preload("res://assets/ui/back.svg"),
	"next": preload("res://assets/ui/next.svg"),
	"history": preload("res://assets/ui/social/clock.svg"),
	"fast_forward": preload("res://assets/ui/fast-forward.svg"),
	"chat": preload("res://assets/ui/chat.svg"),
}
## The gap between a button's icon (or pair tag) and its label.
const ICON_GAP := 10
## The white fill of the one primary action on a card.
const PRIMARY_FILL := UiTokens.CREAM
const DEFINITIONS := {
	"record": {"label": "Play", "icon": "play", "primary": true, "hint": PlayerCopy.ACTION_BUTTONS_720AD17C8CC7},
	"resume": {"label": "Resume", "icon": "play", "primary": true, "hint": PlayerCopy.ACTION_BUTTONS_B35F6908BD12},
	"retry": {"label": "Try again", "icon": "retry", "primary": false, "hint": PlayerCopy.ACTION_BUTTONS_E434AB682F32},
	"preview": {"label": "Preview", "icon": "play", "primary": false, "hint": PlayerCopy.ACTION_BUTTONS_7AD5ED12D806},
	"save": {"label": "Save turn", "icon": "save", "primary": true, "hint": PlayerCopy.ACTION_BUTTONS_6FB275114778},
	"finish": {"label": "Finish", "icon": "finish", "primary": false, "hint": PlayerCopy.ACTION_BUTTONS_7B0D22BC0FEC},
	# The Falls finale's one button (presentation/ending_player.gd), in Finish's spot and look.
	"jump": {"label": "Jump", "icon": "jump", "primary": false, "hint": "Hop across to the raft."},
	# The HUD's icon-only chat button beside Pause (chapter_controls.gd): its label is for the screen reader.
	"chat": {"label": "Quick chat", "icon": "chat", "primary": false, "hint": "Say something."},
	# The HUD's Ask Elder button beside Pause (chapter_controls.gd), repainted as an item button.
	"elder": {"label": "Ask", "icon": "next", "primary": false, "hint": "Get a hint."},
	"pause": {"label": "Pause", "icon": "pause", "primary": false, "hint": "Pause the game."},
	"continue": {"label": "Continue", "icon": "next", "primary": true, "hint": PlayerCopy.ACTION_BUTTONS_C3D6912E5E40},
	"back": {"label": "Back", "icon": "back", "primary": false, "hint": PlayerCopy.ACTION_BUTTONS_09F37563336D},
	# A turn ending's card (turn_endings.gd): trying again is the way on.
	"try_again": {"label": "Try again", "icon": "retry", "primary": true, "hint": PlayerCopy.ACTION_BUTTONS_E434AB682F32},
	"retry_save": {"label": "Retry save", "icon": "retry", "primary": true, "hint": PlayerCopy.ACTION_BUTTONS_DCBA5AB65E41},
	# A chapter save that could not be verified (relay_preview.gd _show_error).
	"start_over": {"label": "Start over", "icon": "retry", "primary": true, "hint": PlayerCopy.START_OVER_HINT},
	"leave_unsaved": {"label": "Leave without saving", "icon": "back", "primary": false, "hint": PlayerCopy.ACTION_BUTTONS_46C4ED81FF3A},
	"check_saved": {"label": "Check status", "icon": "retry", "primary": true, "hint": PlayerCopy.ACTION_BUTTONS_2C04AA881C37},
	"replay": {"label": "Replay", "icon": "play", "primary": false, "hint": PlayerCopy.ACTION_BUTTONS_AFC0AFCCC64C},
	"replays": {"label": "Replays", "icon": "history", "primary": false, "hint": PlayerCopy.ACTION_BUTTONS_6ABB187E5B3A},
	"review": {"label": "Review", "icon": "next", "primary": true, "hint": PlayerCopy.ACTION_BUTTONS_2EA711DFB723},
	"cancel": {"label": "Cancel", "icon": "back", "primary": false, "hint": PlayerCopy.ACTION_BUTTONS_D425C3411671},
	# While a finished spirit waits for its friend's memory.
	"fast_forward": {"label": "Fast-forward", "icon": "fast_forward", "primary": false, "hint": "Hold to play the memory faster."},
	"skip_wait": {"label": "Skip to end", "icon": "next", "primary": false, "hint": "Jump to the end of the memory."},
}

static func create(action_id: String, callback: Callable, primary: Variant = null) -> Button:
	var button := Button.new()
	button.custom_minimum_size.y = 50
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.focus_mode = Control.FOCUS_ALL
	apply(button, action_id, primary)
	button.pressed.connect(callback)
	return button

## `primary` overrides the action's own look (null keeps it): a card has one
## primary (white) action, so single_primary() draws the others quiet.
static func apply(button: Button, action_id: String, primary: Variant = null) -> void:
	assert(DEFINITIONS.has(action_id), "Unknown shared button action: " + action_id)
	var definition: Dictionary = DEFINITIONS[action_id]
	button.text = definition.label
	button.icon = ICONS[definition.icon]
	button.tooltip_text = definition.hint
	button.set_meta("action_id", action_id)
	var is_primary: bool = definition.primary if primary == null else bool(primary)
	button.set_meta("primary", is_primary and action_id not in ["back", "leave_unsaved"])
	button.add_theme_constant_override("h_separation", ICON_GAP)
	button.add_theme_constant_override("icon_max_width", 22)
	if action_id in ["back", "leave_unsaved"]:
		ControlTheme.danger(button, ICONS.back)
		button.add_theme_color_override("icon_normal_color", ControlTheme.DANGER_INK)
		button.add_theme_color_override("icon_hover_color", ControlTheme.DANGER_INK)
		button.add_theme_color_override("icon_pressed_color", ControlTheme.DANGER_INK)
		button.add_theme_color_override("icon_hover_pressed_color", ControlTheme.DANGER_INK)
		button.add_theme_color_override("icon_disabled_color", Color("b8aaa5"))
		return
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var disabled := state == "disabled"
		var fill := Color("3e5e55") if disabled else PRIMARY_FILL if is_primary else Color("254b45")
		if state == "hover": fill = Color("ffffff") if is_primary else Color("325e54")
		if state in ["pressed", "hover_pressed"]: fill = Color("a6d9c4") if is_primary else Color("386a5e")
		var foreground := Color("9aaaa3") if disabled else ControlTheme.INK if is_primary else ControlTheme.CREAM
		var style := ControlTheme.rounded(fill, 16, Color.TRANSPARENT if is_primary else Color("54766a"))
		style.content_margin_left = 16
		style.content_margin_right = 16
		button.add_theme_stylebox_override(state, style)
		button.add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", foreground)
		button.add_theme_color_override("icon_" + state + "_color", foreground)
	button.add_theme_color_override("font_focus_color", ControlTheme.INK if is_primary else ControlTheme.CREAM)
	button.add_theme_color_override("icon_focus_color", ControlTheme.INK if is_primary else ControlTheme.CREAM)
	button.add_theme_stylebox_override("focus", ControlTheme.rounded(Color.TRANSPARENT, 16, Color("a6d9c4")))
	# Icon and label read as one centred group; icon-only actions stay centred.
	ControlTheme.center_icon_label(button, 16.0)

## Every card has exactly one primary (white) action: the one the player most
## likely wants, which is the first one on the card (cards list the likeliest
## first: continue, then the other ways to play, then look-back, and any
## destructive action last). Later primaries are drawn as ordinary actions.
## Buttons carry "primary" meta (apply, ChapterControls.button); hidden ones
## do not count.
static func single_primary(root: Node) -> void:
	var lead: Button = null
	for node: Node in root.find_children("*", "Button", true, false):
		var button := node as Button
		if button == null or not button.visible or not bool(button.get_meta("primary", false)): continue
		if lead == null:
			lead = button
			continue
		demote(button)

## A button as an ordinary (not primary) action.
static func demote(button: Button) -> void:
	if button.get_meta("action_id", "") != "": apply(button, str(button.get_meta("action_id")), false)
	else: ControlTheme.secondary(button)
	button.set_meta("primary", false)
