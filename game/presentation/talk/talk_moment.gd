extends Control
## The big moment: the camera is close on the speaker, who fills one side; the other side goes dark and holds their name and a
## few large words, with the replies under them. No sticker. In the same 1600 by 720 box as the panel, except the shade,
## which covers the whole screen.
const Cast = preload("res://presentation/talk/talk_cast.gd")
const Answers = preload("res://presentation/talk/talk_answers.gd")
const GoOn = preload("res://presentation/talk/talk_go_on.gd")
const SHADE := """shader_type canvas_item;
uniform float amount = 0.0;
uniform float side = 1.0; // 1: the words stand on the right
void fragment() {
	float x = side > 0.0 ? UV.x : 1.0 - UV.x;
	float dark = smoothstep(0.40, 0.66, x) * 0.93;
	dark = max(dark, 0.30 * smoothstep(0.72, 1.0, UV.y));
	COLOR = vec4(0.027, 0.098, 0.094, dark * amount);
}"""
const COLUMN := 560.0
const RIGHT := 850.0
const LEFT := 150.0
const TOP := 150.0
const WORDS := 46
const NAME := 34
const TALL := 200.0
const SECONDS := 0.5
## With the next words on the other side the dark goes first, in so many seconds, and then comes up over there.
const CLEARS := 0.3

## Where the words' column starts on a screen `aspect` wide to high, in the screen's own measure (-1 to 1 across) from its
## middle toward the words, on `side` of it: nobody looked at reaches past it.
static func column_from(side: float, aspect: float) -> float:
	return (RIGHT - 800.0 if side > 0.0 else 800.0 - LEFT - COLUMN) * 2.0 / maxf(1600.0, 720.0 * aspect)

var reduced := false
var words := Label.new()
var answers := Answers.new()
var shade := ColorRect.new()
var _name := Label.new()
var _more := GoOn.new()
var _amount := 0.0
var _open := false
var _side := 1.0
## The side that is dark now.
var _dark := 1.0
## The camera is still on its way: no name and no words yet.
var _waiting := false
## () -> {slot: the name of its player} (talk_cast.gd who()).
var players: Callable

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1600, 720)
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = SHADE
	shade.material = paint
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for item: Array in [[_name, NAME, Cast.heading()], [words, WORDS, Cast.body()]]:
		var label: Label = item[0]
		label.add_theme_font_override("font", item[2])
		label.add_theme_font_size_override("font_size", item[1])
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_color_override("font_shadow_color", Color(0, 0.04, 0.04, 0.6))
		label.add_theme_constant_override("shadow_offset_y", 3)
		add_child(label)
	words.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	words.add_theme_color_override("font_color", Color("fff8e8"))
	add_child(_more)
	add_child(answers)
	_place()

## `side`: 1 with the words on the right, -1 on the left.
func say(id: String, text: String, side: float) -> void:
	var who := Cast.who(id, players.call() if players.is_valid() else {})
	_open = true
	_side = side
	_name.text = who.name
	_name.add_theme_font_size_override("font_size", Cast.fitted(_name.get_theme_font("font"), who.name, Vector2(COLUMN, 46.0), NAME, 18))
	_name.add_theme_color_override("font_color", who.light)
	words.text = text
	words.add_theme_font_size_override("font_size", Cast.fitted(words.get_theme_font("font"), text, Vector2(COLUMN, TALL), WORDS, 26))
	words.visible_characters = 0
	_more.visible = false
	answers.close()
	if _amount <= 0.0: _darken(side)
	_place()

func _darken(side: float) -> void:
	_dark = side
	(shade.material as ShaderMaterial).set_shader_parameter("side", side)

func hold_words(on: bool) -> void:
	_waiting = on
	# There with a cut, or already: the dark is on the right side from the first frame.
	if not on and _dark != _side: _darken(_side)
	_place()

func ask(replies: Array) -> void:
	answers.reduced = reduced
	answers.ask(replies)

func wait_for_tap(on: bool) -> void:
	_more.reduced = reduced
	_more.visible = on

func close() -> void:
	_open = false
	_more.visible = false
	answers.close()
	# The big words are gone before whoever speaks next comes up; only the shade fades.
	_place()

## Gone now if it was closing (talk_view.gd cut()).
func end_shut() -> void:
	if _open: return
	_amount = 0.0
	_place()

func shown() -> bool:
	return _open

func _process(delta: float) -> void:
	var crosses := _open and _dark != _side
	_amount = move_toward(_amount, 1.0 if _open and not crosses else 0.0, delta / (0.12 if reduced else CLEARS if crosses else SECONDS))
	if crosses and _amount <= 0.0: _darken(_side)
	_place()

func _place() -> void:
	visible = _amount > 0.001
	shade.visible = visible
	(shade.material as ShaderMaterial).set_shader_parameter("amount", smoothstep(0.0, 1.0, _amount))
	modulate.a = _amount
	var x := RIGHT if _side > 0.0 else LEFT
	_name.visible = _open and not _waiting and _dark == _side
	words.visible = _name.visible
	_more.modulate.a = 1.0 if _name.visible or not _open else 0.0
	_name.position = Vector2(x, TOP)
	_name.size = Vector2(COLUMN, 44)
	words.position = Vector2(x, TOP + 52.0)
	words.size = Vector2(COLUMN, TALL)
	_more.position = Vector2(x + COLUMN - 60.0, 720.0 - 46.0)
	answers.position = Vector2(x + 40.0, 0.0)
	answers.size = Vector2(Answers.WIDE, 720.0 - 44.0)
