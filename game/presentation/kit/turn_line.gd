extends CenterContainer
## An open turns stage's turn line (core/physical/open_turns.gd): one chip that
## says whose turn it is and how many turns come after it, the one drawing the
## turn HUD, the room page and the room list share. Three looks: cream with the
## player's pip ("Your turn | 2 turns left"), dark with the friend's pip
## ("Maya's turn | 3 turns left"), and coral for the turn that must finish the
## stage ("Last turn", which fades in). "Turns left" counts the turns after the
## shown one, so turn 8 of 10 says 2. When the count changes the number rolls
## and the chip pops; with Reduce motion everything swaps at once.
## Its view comes from view(); show_line() changes nothing for an unchanged
## view, so a caller may pass it every tick. Presentation only; nothing is
## cached outside the node.
const ControlTheme = preload("res://presentation/control_theme.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SpiritLook = preload("res://presentation/spirit_look.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const DisplayNames = preload("res://services/display_names.gd")
const PipAvatar = preload("res://presentation/kit/pip_avatar.gd")
const FriendPip = preload("res://presentation/kit/friend_pip.gd")
const OwnLook = preload("res://services/own_look.gd")
const TryPill = preload("res://presentation/try_pill.gd")
## The friend's chip: the goal card's dark green, so it holds over grass and rails.
const DARK := Color("193f3a")
const ROLL_SECONDS := 0.22
const POP_SECONDS := 0.2
const FADE_SECONDS := 0.3

## The friend's id, for the look their pip wears (services/turn_looks.gd).
var friend_id := ""
var reduced := false
## The most width the name may take before it ends in an ellipsis (0: whole), for a card of fixed width.
var name_width := 0.0
var _size := 16
var _view: Dictionary = {}
var _who := ""
var _pip_key := ""
var _chip: PanelContainer
var _row: HBoxContainer
var _pip: Control
var _name: Label
var _bar: Label
var _roller: Control
var _num: Label
var _old: Label
var _unit: Label
var _tween: Tween
var _pop_tween: Tween

func _init(font_size: int = 16, reduce_motion: bool = false) -> void:
	name = "TurnLine"
	_size = font_size
	reduced = reduce_motion
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_chip = PanelContainer.new()
	_chip.name = "TurnLineChip"
	_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chip.resized.connect(func() -> void: _chip.pivot_offset = _chip.size * 0.5)
	add_child(_chip)
	_row = HBoxContainer.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", int(font_size * 0.45))
	_chip.add_child(_row)
	_name = _label("TurnLineName")
	_bar = _label("TurnLineBar")
	_bar.text = "|"
	_roller = Control.new()
	_roller.name = "TurnLineRoller"
	_roller.clip_contents = true
	_roller.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roller.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_num = _label("TurnLineCount")
	_old = _label("TurnLineOld")
	_old.visible = false
	_roller.add_child(_num)
	_roller.add_child(_old)
	# A label only takes its font once it is in the tree, so a count set before
	# the chip is shown was measured too small: the roller refits as they change.
	_num.minimum_size_changed.connect(_fit)
	_old.minimum_size_changed.connect(_fit)
	_unit = _label("TurnLineUnit")
	# The count and its unit sit close, as one phrase.
	var count := HBoxContainer.new()
	count.name = "TurnLineLeft"
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count.add_theme_constant_override("separation", int(font_size * 0.28))
	count.add_child(_roller)
	count.add_child(_unit)
	_row.add_child(_name)
	_row.add_child(_bar)
	_row.add_child(count)

func _label(label_name: String) -> Label:
	var label := Label.new()
	label.name = label_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", _size)
	label.add_theme_font_override("font", TryPill._bold())
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label

## The line for an open turns view ({turn, cap, must_finish}) on a stage whose
## first turn is `first_slot`'s: {turn, cap, left, last, friend, slot}. `turn` is
## the one shown: the current one less `offset` (the HUD plays the friend's
## turn back while the current one waits, so it passes 1). `left` counts the
## turns after it (-1 when the shown turn is the previous stage's closing turn).
## `last` is the turn that must finish the stage. {} when there is no count.
static func view(open: Dictionary, first_slot: String, friend: bool = false, offset: int = 0) -> Dictionary:
	var turn := int(open.get("turn", 0))
	var cap := int(open.get("cap", 0))
	if turn < 1 or cap < 2 or first_slot not in ["p0", "p1"]: return {}
	var shown := turn - offset
	var left := cap - shown if shown >= 1 else -1
	var last := (bool(open.get("must_finish", false)) and offset == 0) or left == 0
	return {"turn": shown, "cap": cap, "left": left, "last": last, "friend": friend, "slot": OpenTurns.slot(first_slot, shown)}

## What the chip says for `value` (view()) with the friend named `who`: {state:
## own | friend | last, name, count (-1 for none), unit}.
static func words(value: Dictionary, who: String = "") -> Dictionary:
	var state := "last" if bool(value.get("last", false)) else "friend" if bool(value.get("friend", false)) else "own"
	var shown := DisplayNames.short(who if not who.is_empty() else "your friend")
	var text := PlayerCopy.OPEN_TURNS_LAST_TURN if state == "last" else PlayerCopy.OPEN_TURNS_PARTNER_TURN % shown if state == "friend" else PlayerCopy.OPEN_TURNS_YOUR_TURN
	var left := int(value.get("left", -1))
	var count := -1 if state == "last" or left < 0 else left
	return {"state": state, "name": text, "count": count, "unit": PlayerCopy.OPEN_TURNS_LEFT_ONE if count == 1 else PlayerCopy.OPEN_TURNS_LEFT}

## Shows `value` (view()) with the friend named `who`; an empty view hides the
## chip. Returns whether anything changed.
func show_line(value: Dictionary, who: String = "") -> bool:
	if value == _view and who == _who: return false
	var before := words(_view, _who) if not _view.is_empty() else {}
	_view = value.duplicate()
	_who = who
	visible = not value.is_empty()
	_stop()
	if value.is_empty(): return true
	var now := words(value, who)
	_style(str(now.state))
	_name.text = str(now.name)
	if name_width > 0.0:
		var whole := _name.get_theme_font("font").get_string_size(_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _size).x
		_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if whole > name_width else TextServer.OVERRUN_NO_TRIMMING
		_name.custom_minimum_size.x = name_width if whole > name_width else 0.0
	_bar.visible = int(now.count) >= 0
	_roller.get_parent().visible = _bar.visible
	_unit.text = str(now.unit)
	_set_pip(value)
	var animate := not reduced and not before.is_empty() and is_inside_tree()
	if int(now.count) >= 0: _set_count(int(now.count), int(before.get("count", -1)) if animate else -1)
	if not animate: return true
	if now.state == "last" and before.state != "last": _fade_in()
	elif int(now.count) >= 0 and int(before.get("count", -1)) >= 0 and now.count != before.count: _pop()
	return true

## The chip's text as one line, for tests and screen readers.
func text() -> String:
	if not visible: return ""
	return "%s | %d %s" % [_name.text, int(_num.text), _unit.text] if _bar.visible else _name.text

## The state the chip shows: own, friend or last ("" hidden).
func state() -> String:
	return str(words(_view, _who).state) if not _view.is_empty() else ""

func _style(state_name: String) -> void:
	var fill := ControlTheme.CORAL if state_name == "last" else DARK if state_name == "friend" else ControlTheme.CREAM
	var ink := ControlTheme.CREAM if state_name == "friend" else ControlTheme.INK
	var edge := Color(ControlTheme.INK, 0.25) if state_name != "friend" else Color(ControlTheme.CREAM, 0.2)
	_chip.add_theme_stylebox_override("panel", ControlTheme.padded(ControlTheme.rounded(fill, int(float(_size) * 1.3), edge), float(_size) * 0.5, float(_size) * 0.2))
	for label: Label in [_name, _num, _old, _unit]: label.add_theme_color_override("font_color", ink)
	_bar.add_theme_color_override("font_color", Color(ink, 0.45))

## The shown turn's pip: the player's own look, or the friend's, in the colour
## of the slot that plays the turn. Rebuilt only when that changes.
func _set_pip(value: Dictionary) -> void:
	var friend := bool(value.get("friend", false))
	var hosts := str(value.get("slot", "p0")) == "p0"
	var key := "%s|%s|%s" % [friend, hosts, friend_id if friend else ""]
	if key == _pip_key and is_instance_valid(_pip): return
	_pip_key = key
	if is_instance_valid(_pip): _pip.free()
	var side := float(_size + 9)
	if friend: _pip = FriendPip.make(friend_id, hosts, side)
	else:
		_pip = PipAvatar.new(true, SpiritLook.PEACH if hosts else SpiritLook.MINT, Vector2.ONE * side, true)
		_pip.name = "OwnPip"
		_pip.outfit = OwnLook.outfit()
		_pip.custom_minimum_size = Vector2.ONE * side
		_pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_pip)
	_row.move_child(_pip, 0)

## Puts the count in the roller; with `from` >= 0 the old number rolls up and out
## while the new one rolls in from below.
func _set_count(count: int, from: int) -> void:
	_num.text = str(count)
	_old.text = str(from) if from >= 0 else ""
	_fit()
	_num.position = Vector2.ZERO
	_old.position = Vector2.ZERO
	_old.visible = false
	_num.modulate.a = 1.0

## Sizes the roller to the widest of the numbers it holds.
func _fit() -> void:
	var fit := _num.get_minimum_size().max(_old.get_minimum_size())
	_roller.custom_minimum_size = fit
	_num.size = fit
	_old.size = fit

func _pop() -> void:
	var rise := _roller.custom_minimum_size.y
	_old.visible = true
	_old.modulate.a = 1.0
	_num.position.y = rise
	_num.modulate.a = 0.0
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_old, "position:y", -rise, ROLL_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_old, "modulate:a", 0.0, ROLL_SECONDS)
	_tween.tween_property(_num, "position:y", 0.0, ROLL_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_num, "modulate:a", 1.0, ROLL_SECONDS)
	_chip.scale = Vector2.ONE
	_pop_tween = create_tween()
	_pop_tween.tween_property(_chip, "scale", Vector2.ONE * 1.1, POP_SECONDS * 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(_chip, "scale", Vector2.ONE, POP_SECONDS * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.finished.connect(func() -> void: _old.visible = false)

func _fade_in() -> void:
	_chip.modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(_chip, "modulate:a", 1.0, FADE_SECONDS)

## Ends any motion under way and leaves the chip at rest.
func _stop() -> void:
	for tween: Tween in [_tween, _pop_tween]:
		if tween != null and tween.is_valid(): tween.kill()
	_chip.scale = Vector2.ONE
	_chip.modulate.a = 1.0
	_old.visible = false
