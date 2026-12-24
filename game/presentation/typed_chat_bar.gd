extends Control
## The in-game chat bar (boards 1a and 1c): a slim row of quick line chips and the one typed field, sitting above the phone's
## keyboard while the level stays visible. The chat button next to Pause opens it with the chips (1a); a tap on a friend's
## bubble or its reply arrow opens it already marked "Replying to <name>" (1c). Both are this one field: no second chat.
## What a send does is the flow's (typed_chat_flow.gd); a sent text shows as the pip's normal bubble (the screen does that).
## Signals: `line_picked(args)` a quick chip, `more_pressed` the "..." chip (the full list), `typed(text)` a typed message to
## send, `closed`.
const UiTokens = preload("res://presentation/ui_tokens.gd")
const BackLayers = preload("res://presentation/back_layers.gd")
const ChatBubble = preload("res://presentation/chat_bubble.gd")
const ChatLines = preload("res://core/physical/chat_lines.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Rules = preload("res://presentation/typed_chat_rules.gd")
const Field = preload("res://presentation/typed_chat_field.gd")
const CHAT_ICON = preload("res://assets/ui/chat.svg")
const PANEL := Color("12302d")
const EDGE := Color("2c5a52")
const ICON := UiTokens.CREAM
signal line_picked(args: Array)
signal more_pressed
signal typed(text: String)
signal shield_tapped
signal paused_tapped
signal closed
var field: Field
var chips: HBoxContainer
var settings: Dictionary = {}
var _panel: PanelContainer
var _chip_scroll: ScrollContainer
var _close: Button
var _lines: Button
var _open := false

func _init() -> void:
	name = "TypedChatBar"
	BackLayers.add(self, close)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	_panel.name = "TypedChatPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var look := ControlTheme.rounded(PANEL, 0, EDGE)
	look.set_border_width_all(0)
	look.border_width_top = 2
	look.content_margin_left = 20
	look.content_margin_right = 20
	look.content_margin_top = 12
	look.content_margin_bottom = 12
	_panel.add_theme_stylebox_override("panel", look)
	add_child(_panel)
	field = Field.new("", 76.0, 28, false) # the bar lifts its whole panel itself (_place)
	_panel.add_child(field)
	chips = HBoxContainer.new()
	chips.name = "TypedChatChips"
	chips.add_theme_constant_override("separation", 10)
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id in Rules.CHIPS:
		var args: Array = [id]
		chips.add_child(_chip(ChatLines.phrase(id).text, "Chip%d" % id, func() -> void: line_picked.emit(args)))
	chips.add_child(_more_chip())
	# The chips ride in the panel, between the notes and the field row, so nothing of the level's controls shows through
	# and the field never moves when a note appears above them. A wide row scrolls sideways.
	_chip_scroll = ScrollContainer.new()
	_chip_scroll.name = "TypedChatChipScroll"
	_chip_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_chip_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_chip_scroll.add_child(chips)
	field.add_child(_chip_scroll)
	field.move_child(_chip_scroll, field.row.get_index())
	_close = _round_button("TypedChatClose", PlayerCopy.QUICK_CHAT_CLOSE)
	_close.pressed.connect(close)
	_close.get_child(0).draw.connect(func() -> void:
		var c := (_close.get_child(0) as Control).size * 0.5
		_close.get_child(0).draw_line(c + Vector2(-9, -9), c + Vector2(9, 9), ICON, 3.0, true)
		_close.get_child(0).draw_line(c + Vector2(9, -9), c + Vector2(-9, 9), ICON, 3.0, true))
	_lines = _round_button("TypedChatLines", PlayerCopy.TYPED_QUICK_LINES)
	_lines.pressed.connect(func() -> void: _chip_scroll.visible = not _chip_scroll.visible)
	var icon := TextureRect.new()
	icon.texture = CHAT_ICON
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 14
	icon.offset_top = 14
	icon.offset_right = -14
	icon.offset_bottom = -14
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.add_child(icon)
	field.row.add_child(_close)
	field.row.move_child(_close, 0)
	field.row.add_child(_lines)
	field.row.move_child(_lines, 1)
	field.submitted.connect(func(text: String) -> void: typed.emit(text))
	field.shield_tapped.connect(func() -> void: shield_tapped.emit())
	field.paused_tapped.connect(func() -> void: paused_tapped.emit())

func _round_button(button_name: String, spoken: String) -> Button:
	var button := Button.new()
	button.name = button_name
	button.custom_minimum_size = Vector2(76, 76)
	button.focus_mode = Control.FOCUS_NONE
	button.accessibility_name = spoken
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, ControlTheme.rounded(Color("1f4f48") if state != "pressed" else Color("2f6a5f"), 30, Color("3f6f64")))
	var drawn := Control.new()
	drawn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	drawn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(drawn)
	return button

## One quick line: the chat bubble's own look (cream, tan edge, the sender's dot) as a tap target of at least 1 cm.
func _chip(text: String, chip_name: String, on_press: Callable, spoken: String = "") -> Button:
	var button := Button.new()
	button.name = chip_name
	button.focus_mode = Control.FOCUS_NONE
	button.accessibility_name = spoken if not spoken.is_empty() else text
	var bubble := ChatBubble.make(text, "peach", ChatBubble.TAIL_NONE, 28)
	button.custom_minimum_size = Vector2(bubble.size.x, maxf(bubble.size.y, 72.0))
	var blank := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "disabled", "focus"]: button.add_theme_stylebox_override(state, blank)
	bubble.position = Vector2(0, (button.custom_minimum_size.y - bubble.size.y) * 0.5)
	button.add_child(bubble)
	button.pressed.connect(on_press)
	return button

## The "..." chip: a plain round button (no sender dot) that opens the full list.
func _more_chip() -> Button:
	var button := Button.new()
	button.name = "ChipMore"
	button.text = "..."
	button.focus_mode = Control.FOCUS_NONE
	button.accessibility_name = PlayerCopy.QUICK_CHAT_ADD_LINE
	button.custom_minimum_size = Vector2(72, 72)
	button.add_theme_font_size_override("font_size", 28)
	for color in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: button.add_theme_color_override(color, ChatBubble.INK)
	for state in ["normal", "hover", "pressed", "focus"]: button.add_theme_stylebox_override(state, ControlTheme.rounded(ChatBubble.FILL, 36, ChatBubble.EDGE))
	button.pressed.connect(func() -> void: more_pressed.emit())
	return button

## Opens above the keyboard. `reply`: {"name", "text", "color"} of a friend's bubble (board 1c: no chips until the lines button
## asks for them); {} is the plain bar with the chips (board 1a).
func open(placeholder: String, reply: Dictionary = {}) -> void:
	_open = true
	visible = true
	field.set_placeholder(placeholder)
	if reply.is_empty(): field.set_reply()
	else: field.set_reply(str(reply.get("name", "")), str(reply.get("text", "")), str(reply.get("color", "peach")))
	_chip_scroll.visible = reply.is_empty()
	_place()
	if field.mode == Rules.MODE_FIELD: field.input.grab_focus.call_deferred()

func close() -> void:
	if not _open: return
	_open = false
	visible = false
	field.input.release_focus()
	field.set_reply()
	closed.emit()

func is_open() -> bool:
	return _open

## The phone's keyboard height in this control's pixels (0 on a desktop or when it is hidden).
func keyboard_height() -> float:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD): return 0.0
	var raw := float(DisplayServer.virtual_keyboard_get_height())
	if raw <= 0.0: return 0.0
	var window := DisplayServer.window_get_size()
	return raw * size.y / maxf(float(window.y), 1.0)

func _process(_delta: float) -> void:
	if _open: _place()

func _place() -> void:
	var keyboard := keyboard_height()
	field.fit_reply(size.x - _panel.get_theme_stylebox("panel").get_minimum_size().x)
	_panel.size = Vector2(size.x, 0)
	_panel.size = Vector2(size.x, _panel.get_combined_minimum_size().y)
	_panel.position = Vector2(0, size.y - keyboard - _panel.size.y)
	_chip_scroll.custom_minimum_size.y = chips.get_combined_minimum_size().y

## The bar's top edge in this control's space: what bubbles and the level's controls keep clear of.
func top_edge() -> float:
	return _panel.position.y

## Whether the chip row shows.
func chips_shown() -> bool:
	return _chip_scroll.visible
