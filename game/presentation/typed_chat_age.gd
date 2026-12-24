extends RefCounted
## The one-time age question before a first typed message (board 6): a pop-up card (InGameModal) with a year wheel, then a
## result card that says where typing works. Only "under 13 or not" is ever kept (services/typed_chat.gd); the year goes to
## the server once and is not stored here. `ask` answers true once the age is on the server, false when the player closes it.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const TypedChat = preload("res://services/typed_chat.gd")
const ROW := 52.0
const ROWS := 5
const OLDEST := 100
const YOUNGEST := 3
signal finished(answer: Dictionary)

## The wheel: five years, the middle one picked. A drag, the mouse wheel or a tap on a row moves it; no animation to wait for.
## Nothing is picked at first (a dash shows in the middle): the first move, drag or tap picks the newest year, then it scrolls.
class YearWheel extends Control:
	signal changed(year: int)
	var year := 0
	var newest := 2023
	var oldest := 1926
	var picked := false
	var _drag := 0.0
	var _font: FontVariation
	func _init() -> void:
		name = "YearWheel"
		custom_minimum_size = Vector2(0, ROW * ROWS)
		mouse_filter = Control.MOUSE_FILTER_STOP
		_font = FontVariation.new()
		_font.base_font = LazyScripts.fetch("res://assets/fonts/fredoka.ttf")
		_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600.0}
	func set_year(value: int) -> void:
		if not picked:
			picked = true
			year = newest
		else:
			var next := clampi(value, oldest, newest)
			if next == year: return
			year = next
		changed.emit(year)
		queue_redraw()
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP: set_year(year + 1)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN: set_year(year - 1)
			elif event.button_index == MOUSE_BUTTON_LEFT:
				_drag = 0.0
				var steps := roundi((event.position.y - size.y * 0.5) / ROW)
				if not picked or absi(steps) >= 1: set_year(year - steps)
		elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_drag += event.relative.y
			while absf(_drag) >= ROW:
				set_year(year + (1 if _drag > 0.0 else -1))
				_drag -= ROW * signf(_drag)
		elif event is InputEventScreenDrag:
			_drag += event.relative.y
			while absf(_drag) >= ROW:
				set_year(year + (1 if _drag > 0.0 else -1))
				_drag -= ROW * signf(_drag)
	func _draw() -> void:
		var pick := Rect2(Vector2(8, size.y * 0.5 - ROW * 0.5), Vector2(size.x - 16, ROW))
		draw_style_box(ThemeRules.rounded(Color("3d7466"), 20, Color("5b8c7e")), pick)
		if not picked:
			var dash := "–"
			var dash_width := _font.get_string_size(dash, HORIZONTAL_ALIGNMENT_CENTER, -1, 40).x
			draw_string(_font, Vector2((size.x - dash_width) * 0.5, size.y * 0.5 + 40 * 0.36), dash, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(0.93, 0.94, 0.86, 0.5))
			return
		for offset in range(-2, 3):
			var value := year - offset
			if value > newest or value < oldest: continue
			var fade := 1.0 if offset == 0 else (0.62 if absi(offset) == 1 else 0.34)
			var px := 40 if offset == 0 else (30 if absi(offset) == 1 else 24)
			var text := str(value)
			var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, px).x
			var y := size.y * 0.5 + offset * ROW + px * 0.36
			draw_string(_font, Vector2((size.x - width) * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.93, 0.94, 0.86, fade))

var _typed: RefCounted
var _toast: Callable
var _answered := false
var _done := false
## The answer is on its way: Continue waits, whatever the wheel does (a member, since a lambda only copies a local).
var _sending := false

## Opens the question over `parent`. `typed` is the TypedChat service; `toast` shows a line (Callable(String)).
func ask(parent: Control, typed: RefCounted, toast: Callable, opener: Control = null) -> bool:
	_typed = typed
	_toast = toast
	_question(parent, opener)
	var result: Dictionary = await finished
	return bool(result.get("answered", false))

func _question(parent: Control, opener: Control) -> void:
	var modal: Control = InGameModal.open(parent, "TypedChatAge", PlayerCopy.TYPED_AGE_TITLE, PlayerCopy.TYPED_AGE_ASK, opener)
	modal.widen(460)
	var now: int = Time.get_date_dict_from_system(true).year
	var wheel := YearWheel.new()
	wheel.newest = now - YOUNGEST
	wheel.oldest = now - OLDEST
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", ThemeRules.rounded(Color("1a413c"), 22, Color("3f6f64")))
	frame.add_child(wheel)
	modal.content.add_child(frame)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 14)
	modal.content.add_child(buttons)
	var go := Button.new()
	go.name = "TypedAgeContinue"
	go.text = PlayerCopy.TYPED_AGE_CONTINUE
	go.custom_minimum_size.y = UiTokens.CARD_BUTTON_HEIGHT
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.disabled = true
	var later := Button.new()
	later.name = "TypedAgeNotNow"
	later.text = PlayerCopy.TYPED_AGE_NOT_NOW
	later.custom_minimum_size.y = UiTokens.CARD_BUTTON_HEIGHT
	later.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeRules.secondary(later)
	buttons.add_child(go)
	buttons.add_child(later)
	var settle := func() -> void:
		if not _answered: _finish({"answered": false})
	modal.tree_exiting.connect(settle)
	later.pressed.connect(func() -> void: modal.close())
	wheel.changed.connect(func(_year: int) -> void: go.disabled = _sending)
	go.pressed.connect(func() -> void:
		if go.disabled or not wheel.picked: return
		_sending = true
		go.disabled = true
		var reply: Dictionary = await _typed.answer_age(wheel.year)
		_sending = false
		if not is_instance_valid(go): return
		go.disabled = false
		if not reply.get("ok", false):
			if _toast.is_valid(): _toast.call(PlayerCopy.PEOPLE_FAILED)
			return
		_answered = true
		var under13 := not bool(reply.get("strangers", false))
		modal.close(false)
		_result(parent, under13)
	)

## The result card: where typing works, for the answer just given.
func _result(parent: Control, under13: bool) -> void:
	var modal: Control = InGameModal.open(parent, "TypedChatReady", PlayerCopy.TYPED_READY_TITLE)
	modal.widen(460)
	modal.hide_close()
	_row(modal, PlayerCopy.TYPED_READY_FRIENDS, PlayerCopy.TYPED_READY_FRIENDS_NOTE, true)
	_row(modal, PlayerCopy.TYPED_READY_OTHERS, PlayerCopy.TYPED_READY_OTHERS_QUICK if under13 else PlayerCopy.TYPED_READY_OTHERS_TYPE, not under13)
	modal.add_actions(PlayerCopy.TYPED_READY_GOT_IT, func() -> void: modal.close(), "")
	modal.tree_exiting.connect(func() -> void: _finish({"answered": true}))

func _row(modal: Control, title: String, note: String, on: bool) -> void:
	var panel := PanelContainer.new()
	panel.name = "TypedReadyRow%d" % modal.content.get_child_count()
	var row_look := ThemeRules.rounded(Color("1a413c"), 18, Color("3f6f64"))
	row_look.set_border_width_all(2)
	row_look.content_margin_left = 20
	row_look.content_margin_right = 20
	row_look.content_margin_top = 12
	row_look.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", row_look)
	var line := HBoxContainer.new()
	panel.add_child(line)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(words)
	var head: Label = modal.label(title, 22, words)
	head.add_theme_color_override("font_color", Color("f4f2e2"))
	var sub: Label = modal.label(note, 18, words)
	sub.add_theme_color_override("font_color", UiTokens.MUTED)
	var mark := Control.new()
	mark.custom_minimum_size = Vector2(74, 40)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.draw.connect(func() -> void:
		if on:
			mark.draw_circle(Vector2(20, 20), 17, Color("f2b886"))
			mark.draw_circle(Vector2(46, 20), 17, Color("8fd8c8"))
			mark.draw_arc(Vector2(46, 20), 17, 0.0, TAU, 24, UiTokens.CREAM, 2.0, true)
		else:
			mark.draw_circle(Vector2(46, 20), 17, Color("9aa8a4"))
			mark.draw_arc(Vector2(46, 20), 17, 0.0, TAU, 24, UiTokens.CREAM, 2.0, true))
	mark.name = "On" if on else "Off"
	line.add_child(mark)
	modal.content.add_child(panel)

func _finish(answer: Dictionary) -> void:
	if _done: return
	_done = true
	finished.emit(answer)
