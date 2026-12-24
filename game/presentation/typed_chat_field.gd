extends VBoxContainer
## The one typed chat field, worn by the in-game bar (typed_chat_bar.gd) and the room drawer (typed_chat_drawer.gd): a cream
## one-line field with a round send button, and above it, only when needed, a calm line for a message that can't be sent
## (the text stays in the field), the "Replying to" pill, or, in place of the field, the short reason typing is paused
## with its end date. A stranger room adds a small shield inside the field. Presentation only: the screen decides what a
## send does (typed_chat_flow.gd) and tells the field the result with `finish`.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const ChatBubble = preload("res://presentation/chat_bubble.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Rules = preload("res://presentation/typed_chat_rules.gd")
const TypedChat = preload("res://services/typed_chat.gd")
const Look = preload("res://presentation/empty_state_art.gd")
const KeyboardLift = preload("res://presentation/kit/keyboard_lift.gd")
const TEAL := Color("1d4a45")
const TEAL_EDGE := Color("3f6f64")
const ICON_INK := UiTokens.CREAM
signal submitted(text: String)
signal shield_tapped
## A tap on the paused field: the screen says why in a toast (a gated tap always answers).
signal paused_tapped
## The row: slots for buttons before the field (the bar's close and quick lines buttons) are added at index 0 by the host.
var row: HBoxContainer
var input: LineEdit
var send_button: Button
var side := 60.0
var font_size := 26
var _calm: PanelContainer
var _calm_label: Label
var _reply: PanelContainer
var _reply_label: Label
var _reply_width := 0.0
var _reply_dot := Color("f2b886")
var _paused: PanelContainer
var _paused_label: Label
var _paused_date: Label
var _shield: Control
var _look: StyleBoxFlat
var _narrow := false
var _font: FontVariation
var _busy := false
var mode := Rules.MODE_FIELD

## lift_with_keyboard: the field lifts itself above the phone keyboard (KeyboardLift). The bar passes false, because it
## places its whole panel above the keyboard and a second lift would dim the page over the bar.
func _init(placeholder: String = "", field_side: float = 60.0, size_px: int = 26, lift_with_keyboard := true) -> void:
	name = "TypedChatField"
	side = field_side
	font_size = size_px
	add_theme_constant_override("separation", 8)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_calm = _pill("TypedChatCalm", ChatBubble.FILL, ChatBubble.EDGE)
	_calm_label = _pill_label(_calm, ChatBubble.INK, false)
	_calm.visible = false
	add_child(_calm)
	_reply = _pill("TypedChatReplying", TEAL, TEAL_EDGE)
	_reply_label = _pill_label(_reply, ICON_INK, false)
	# A long line ends in dots: its label asks for no width of its own (fit_reply gives it one).
	_reply_label.clip_text = true
	_reply_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_reply.visible = false
	add_child(_reply)
	row = HBoxContainer.new()
	row.name = "TypedChatRow"
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	input = LineEdit.new()
	input.name = "TypedChatInput"
	input.placeholder_text = placeholder
	input.max_length = TypedChat.MAX_CHARS
	input.custom_minimum_size = Vector2(120, side)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.context_menu_enabled = false
	input.add_theme_font_override("font", _nunito())
	input.add_theme_font_size_override("font_size", font_size)
	input.add_theme_color_override("font_color", ChatBubble.INK)
	input.add_theme_color_override("font_placeholder_color", Color(0.13, 0.25, 0.23, 0.5))
	input.add_theme_color_override("caret_color", ChatBubble.INK)
	input.add_theme_color_override("selection_color", Color("a6d9c4"))
	_look = ControlTheme.rounded(Color("fff6e2"), int(side * 0.5), ChatBubble.EDGE)
	var look := _look
	look.content_margin_left = side * 0.4
	look.content_margin_right = side * 0.4 + 6.0
	for state in ["normal", "focus", "read_only"]: input.add_theme_stylebox_override(state, look)
	input.text_submitted.connect(func(_text: String) -> void: _submit())
	input.text_changed.connect(func(_text: String) -> void: hide_calm())
	row.add_child(input)
	if lift_with_keyboard: KeyboardLift.attach(input)
	_shield = _shield_icon()
	_shield.visible = false
	input.add_child(_shield)
	_paused = _pill("TypedChatPaused", TEAL, TEAL_EDGE)
	_paused.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_paused.custom_minimum_size.y = side
	var paused_row := _paused.get_child(0) as HBoxContainer
	_paused_label = _pill_label(_paused, ICON_INK, false)
	_paused_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_paused_date = Label.new()
	_paused_date.name = "TypedChatBackOn"
	_paused_date.add_theme_font_override("font", _nunito())
	_paused_date.add_theme_font_size_override("font_size", font_size - 2)
	_paused_date.add_theme_color_override("font_color", ICON_INK)
	var date_box := PanelContainer.new()
	var date_look := ControlTheme.rounded(Color("2a5a52"), 22, TEAL_EDGE)
	date_look.content_margin_left = 16
	date_look.content_margin_right = 16
	date_look.content_margin_top = 6
	date_look.content_margin_bottom = 6
	date_box.add_theme_stylebox_override("panel", date_look)
	date_box.add_child(_paused_date)
	date_box.name = "TypedChatBackOnChip"
	paused_row.add_child(date_box)
	_paused.visible = false
	_paused.mouse_filter = Control.MOUSE_FILTER_STOP
	_paused.gui_input.connect(func(event: InputEvent) -> void:
		if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed): paused_tapped.emit())
	row.add_child(_paused)
	send_button = Button.new()
	send_button.name = "TypedChatSend"
	send_button.custom_minimum_size = Vector2(side, side)
	send_button.focus_mode = Control.FOCUS_NONE
	send_button.accessibility_name = PlayerCopy.TYPED_SEND
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var fill := ControlTheme.rounded(Color("1f4f48") if state != "pressed" else Color("2f6a5f"), int(side * 0.5), TEAL_EDGE)
		send_button.add_theme_stylebox_override(state, fill)
	send_button.pressed.connect(_submit)
	var plane := Control.new()
	plane.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	plane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plane.draw.connect(func() -> void: _draw_plane(plane))
	send_button.add_child(plane)
	row.add_child(send_button)

func _nunito() -> FontVariation:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = LazyScripts.fetch("res://assets/fonts/nunito.ttf")
		_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700.0}
	return _font

func _pill(pill_name: String, fill: Color, edge: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.name = pill_name
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var look := ControlTheme.rounded(fill, 30, edge)
	look.set_border_width_all(2)
	look.content_margin_left = 18
	look.content_margin_right = 18
	look.content_margin_top = 8
	look.content_margin_bottom = 8
	pill.add_theme_stylebox_override("panel", look)
	var inner := HBoxContainer.new()
	inner.add_theme_constant_override("separation", 10)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(inner)
	var mark := Control.new()
	mark.custom_minimum_size = Vector2(26, 26)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.name = "Mark"
	mark.draw.connect(func() -> void: _draw_mark(mark, pill_name))
	inner.add_child(mark)
	return pill

func _pill_label(pill: PanelContainer, color: Color, wrap: bool) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", _nunito())
	label.add_theme_font_size_override("font_size", font_size - 2)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap: label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	(pill.get_child(0) as HBoxContainer).add_child(label)
	return label

## The little mark at the start of each pill: a "!" ring on the calm line, the friend's dot on Replying, a lock when paused.
func _draw_mark(mark: Control, pill_name: String) -> void:
	var center := mark.size * 0.5
	match pill_name:
		"TypedChatCalm":
			mark.draw_arc(center, 11.0, 0.0, TAU, 24, Color("b5502f"), 2.5, true)
			mark.draw_line(center + Vector2(0, -5), center + Vector2(0, 2), Color("b5502f"), 2.5, true)
			mark.draw_circle(center + Vector2(0, 6), 1.8, Color("b5502f"))
		"TypedChatReplying":
			mark.draw_circle(center, 10.0, _reply_dot)
		"TypedChatPaused":
			mark.draw_rect(Rect2(center + Vector2(-8, -2), Vector2(16, 12)), ICON_INK, false, 2.5, true)
			mark.draw_arc(center + Vector2(0, -3), 5.5, PI, TAU, 12, ICON_INK, 2.5, true)

func _draw_plane(plane: Control) -> void:
	var c := plane.size * 0.5
	var u := side * 0.2
	var points := PackedVector2Array([c + Vector2(-u, -u * 0.1), c + Vector2(u * 1.05, -u * 1.0), c + Vector2(u * 0.35, u * 1.0), c + Vector2(-u * 0.05, u * 0.15)])
	plane.draw_colored_polygon(points, ICON_INK)

func _shield_icon() -> Control:
	var icon := Control.new()
	icon.name = "TypedChatShield"
	icon.custom_minimum_size = Vector2(44, 44)
	icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	icon.offset_left = -side * 0.4 - 36.0
	icon.offset_right = -side * 0.4 + 8.0
	icon.offset_top = -22.0
	icon.offset_bottom = 22.0
	icon.accessibility_name = PlayerCopy.TYPED_STRANGER_RULES
	icon.mouse_filter = Control.MOUSE_FILTER_STOP
	icon.draw.connect(func() -> void:
		var c := icon.size * 0.5
		var ink := Color("2f6a5f")
		var shape := PackedVector2Array([c + Vector2(0, -13), c + Vector2(11, -9), c + Vector2(11, 1), c + Vector2(0, 13), c + Vector2(-11, 1), c + Vector2(-11, -9), c + Vector2(0, -13)])
		icon.draw_polyline(shape, ink, 2.5, true)
		icon.draw_polyline(PackedVector2Array([c + Vector2(-4.5, 0), c + Vector2(-1, 3.5), c + Vector2(5, -3.5)]), ink, 2.5, true))
	icon.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: shield_tapped.emit()
		elif event is InputEventScreenTouch and event.pressed: shield_tapped.emit())
	return icon

## Which field shows: the typing field, or (paused, quick lines only) the reason that stands in its place.
func set_mode(new_mode: String, restricted: Dictionary = {}) -> void:
	mode = new_mode
	var typing := new_mode == Rules.MODE_FIELD
	input.visible = typing
	_paused.visible = not typing
	send_button.visible = typing
	if not typing:
		hide_calm()
		var restricted_now := new_mode == Rules.MODE_RESTRICTED
		_paused_label.text = Rules.paused_line(restricted) if restricted_now else PlayerCopy.TYPED_QUICK_ONLY
		_paused_date.get_parent().visible = restricted_now and not _narrow
		_paused_date.text = Rules.back_on(restricted) if restricted_now else ""
		# A narrow home has no room for the date chip beside the reason: the date ends the reason's own words.
		if _narrow and restricted_now: _paused_label.text += " " + _paused_date.text + "."
		_paused.get_child(0).get_child(0).queue_redraw()

func set_shield(on: bool) -> void:
	_shield.visible = on and mode == Rules.MODE_FIELD
	# The words end before the shield, never under it.
	_look.content_margin_right = side * 0.4 + 6.0 + (44.0 if _shield.visible else 0.0)

## A narrow home (the drawer): the paused reason wraps at the room it has instead of asking for its full line.
func narrow() -> void:
	_narrow = true
	_paused_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_paused_label.custom_minimum_size.x = 120.0
	# The calm line wraps too: a long one never widens the drawer.
	_calm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_calm_label.custom_minimum_size.x = 120.0
	_calm_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_calm.size_flags_horizontal = Control.SIZE_FILL
	_paused.custom_minimum_size.y = 0.0

func set_placeholder(text: String) -> void:
	input.placeholder_text = text

## The "Replying to <name>" pill above the field, with the line being answered; no arguments clears it.
func set_reply(who: String = "", line: String = "", color_name: String = "peach") -> void:
	_reply.visible = not who.is_empty()
	if who.is_empty(): return
	_reply_dot = Look.SPIRITS.get(color_name, Look.PEACH)
	_reply_label.text = "%s  %s" % [PlayerCopy.TYPED_REPLYING % who, line]
	_reply_width = _reply_label.get_theme_font("font").get_string_size(_reply_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _reply_label.get_theme_font_size("font_size")).x + 2.0
	_reply.get_child(0).get_child(0).queue_redraw()

## Gives the "Replying to" pill the width of its line, never more than `room`: a long one would push Send off the screen.
func fit_reply(room: float) -> void:
	var chrome: float = _reply.get_theme_stylebox("panel").get_minimum_size().x + 26.0 + 10.0
	var width := minf(_reply_width, maxf(room - chrome, 0.0))
	if not is_equal_approx(_reply_label.custom_minimum_size.x, width): _reply_label.custom_minimum_size.x = width

func replying() -> bool:
	return _reply.visible

func show_calm(line: String) -> void:
	if line.is_empty():
		hide_calm()
		return
	_calm_label.text = line
	_calm.visible = true

func hide_calm() -> void:
	_calm.visible = false

func calm_text() -> String:
	return _calm_label.text if _calm.visible else ""

## A send is on its way: the button waits (a second tap does nothing, the service refuses it too).
func set_busy(busy: bool) -> void:
	_busy = busy
	send_button.disabled = busy
	send_button.modulate = Color(1, 1, 1, 0.6) if busy else Color.WHITE

func _submit() -> void:
	if _busy or mode != Rules.MODE_FIELD: return
	var text := TypedChat.clean(input.text)
	if text.is_empty(): return
	submitted.emit(text)

## What a tap on the paused field says: the reason and, for a pause, when it ends.
func paused_note() -> String:
	return _paused_label.text if mode == Rules.MODE_QUICK_ONLY or _narrow else "%s %s." % [_paused_label.text, _paused_date.text]

## The send's answer: sent leaves only `left`, the words typed on since (Rules.typed_since); a refusal keeps the text and says
## why in one calm line.
func finish(ok: bool, line: String = "", left: String = "") -> void:
	set_busy(false)
	if ok:
		input.text = left
		input.caret_column = left.length()
		set_reply()
		hide_calm()
	else:
		show_calm(line)
