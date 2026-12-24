extends Control
## How a story bubble looks (talk_bubble.gd LOOK): a little dark plank of the talk panel's wood, cream words, and the speaker's
## sticker on its left end. No name: the face says who. A friend's chat is cream paper with a colour dot (chat_bubble.gd).
## Any other look has the same members: _init(id, text, mood, sticker), `size`, `words`, `margin` (what sticks out left, over,
## right and under) and point(x), where the tail goes, or a negative x for none.
const Plank = preload("res://presentation/talk/talk_plank.gd")
const Sticker = preload("res://presentation/talk/talk_sticker.gd")
const Cast = preload("res://presentation/talk/talk_cast.gd")
const FONT := 27
const WIDE := 400.0
const FACE := 106.0
const RIM := 0.034
const TAIL := 10.0
const CREAM := Color("fbf0d8")
const TAIL_WOOD := Color("483224")

var words := Label.new()
var margin := Vector4(0, 0, 0, TAIL)
var _tail_x := -1.0

func _init(id: String, text: String, mood: String, sticker: Control) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var body := Cast.body()
	var faced := Sticker.has(id)
	var left := 74.0 if faced else 22.0
	var wide := minf(body.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT).x + 4.0, WIDE)
	var tall: float = body.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, wide, FONT).y
	size = Vector2(left + wide + 24.0, tall + 27.0)
	var wood := Plank.new(Plank.DARK, 7.0, float(absi(text.hash()) % 9) + 1.0)
	wood.lift = 5.0
	wood.size = size
	add_child(wood)
	# Wrapping first: a label that ever measured its text unwrapped never gets narrower than that again.
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.text = text
	words.position = Vector2(left, 13.0)
	words.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	words.add_theme_font_override("font", body)
	words.add_theme_font_size_override("font_size", FONT)
	words.add_theme_color_override("font_color", CREAM)
	words.size = Vector2(wide, tall)
	add_child(words)
	if faced:
		sticker.rim = RIM
		sticker.size = Vector2(FACE, FACE)
		sticker.position = Vector2(12.0 - FACE * 0.5, (size.y - FACE) * 0.5 - 6.0)
		sticker.show_speaker(id, mood)
		add_child(sticker)
		margin = Vector4(FACE * 0.32, maxf(-sticker.position.y, 0.0), 0, TAIL)
	else: sticker.free()

func point(x: float) -> void:
	if is_equal_approx(x, _tail_x): return
	_tail_x = x
	queue_redraw()

func _draw() -> void:
	if _tail_x < 0.0: return
	var x := clampf(_tail_x, 26.0, size.x - 26.0)
	draw_colored_polygon(PackedVector2Array([Vector2(x - 12, size.y - 5), Vector2(x + 12, size.y - 5), Vector2(x + 2, size.y + TAIL)]), TAIL_WOOD)
