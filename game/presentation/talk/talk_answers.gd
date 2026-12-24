extends Control
## The reply planks, one to four, stacked up from the foot of this control: the look of both the panel and the big moment.
const Plank = preload("res://presentation/talk/talk_plank.gd")
const Cast = preload("res://presentation/talk/talk_cast.gd")
const INK := Color("3a2316")
const WIDE := 372.0
const TALL := [76.0, 64.0]
const GAP := [14.0, 10.0]
const RISE := 0.38
const SLIDE := 110.0
const FONT := 27
signal picked(index: int)

var reduced := false
var _planks: Array[Button] = []
var _font := Cast.heading()
var _up := 0.0
var _open := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func count() -> int:
	return _planks.size() if _open else 0

func buttons() -> Array[Button]:
	return _planks

## How far up the stack of `many` reaches.
static func height(many: int) -> float:
	var row := 0 if many <= 2 else 1
	return many * TALL[row] + maxi(many - 1, 0) * GAP[row]

func ask(replies: Array) -> void:
	for plank: Button in _planks: plank.queue_free()
	_planks.clear()
	_open = true
	_up = 1.0 if reduced else 0.0
	for index in replies.size(): _planks.append(_made(str(replies[index].text), index, 0 if replies.size() <= 2 else 1))
	_place()

func close() -> void:
	_open = false

func _made(text: String, index: int, row: int) -> Button:
	var button := Button.new()
	button.name = "Reply%d" % index
	button.text = text
	button.size = Vector2(WIDE, TALL[row])
	button.pivot_offset = button.size * 0.5
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_font_override("font", _font)
	var font_size := FONT
	while font_size > 18 and _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > WIDE - 40.0: font_size -= 1
	button.add_theme_font_size_override("font_size", font_size)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]: button.add_theme_color_override(state, INK)
	for state: String in ["normal", "hover", "pressed", "disabled"]: button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color("ffd27a")
	ring.set_border_width_all(3)
	ring.set_corner_radius_all(18)
	button.add_theme_stylebox_override("focus", ring)
	var plank: Control = Plank.new(Plank.LIGHT, 18.0, 14.0 + index * 5.0)
	plank.name = "Plank"
	plank.show_behind_parent = true
	plank.size = button.size
	plank.lift = 8.0
	button.add_child(plank)
	button.button_down.connect(_press.bind(button, true))
	button.button_up.connect(_press.bind(button, false))
	button.pressed.connect(_chosen.bind(index))
	add_child(button)
	return button

func _press(button: Button, down: bool) -> void:
	(button.get_node("Plank") as Control).lift = 2.0 if down else 8.0
	button.modulate = Color(0.86, 0.86, 0.86) if down else Color.WHITE
	button.scale = Vector2.ONE * (0.975 if down else 1.0)

## One answer to a question, however many fingers.
func _chosen(index: int) -> void:
	if not _open: return
	_open = false
	picked.emit(index)

func _process(delta: float) -> void:
	if _planks.is_empty(): return
	_up = move_toward(_up, 1.0 if _open else 0.0, delta / (0.01 if reduced else RISE))
	if _up <= 0.0 and not _open:
		for plank: Button in _planks: plank.queue_free()
		_planks.clear()
		return
	_place()

func _place() -> void:
	var row := 0 if _planks.size() <= 2 else 1
	var top: float = size.y - height(_planks.size())
	for index in _planks.size():
		var k := clampf(_up * (1.0 + 0.3 * (_planks.size() - 1)) - index * 0.3, 0.0, 1.0)
		var eased := 1.0 + 2.2 * pow(k - 1.0, 3) + 1.2 * pow(k - 1.0, 2) if _open else k * k
		_planks[index].position = Vector2((1.0 - eased) * SLIDE, top + index * (TALL[row] + GAP[row]))
		_planks[index].modulate.a = k
