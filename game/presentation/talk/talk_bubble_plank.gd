extends Control
## How a story bubble looks (talk_bubble.gd LOOK): a little dark plank of the talk panel's wood, cream words, and the speaker's
## sticker on its left end. No name: the face says who. A friend's chat is cream paper with a colour dot (chat_bubble.gd).
## Any other look has the same members: _init(id, text, mood, sticker, taps), `size`, `words`, `margin` (what sticks out left, over,
## right and under), point(at), which turns the tail to the speaker, and wait_for_tap(on) on a bubble that takes a tap.
const Plank = preload("res://presentation/talk/talk_plank.gd")
const Sticker = preload("res://presentation/talk/talk_sticker.gd")
const Cast = preload("res://presentation/talk/talk_cast.gd")
const GoOn = preload("res://presentation/talk/talk_go_on.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const FONT := 27
const WIDE := 400.0
const FACE := 159.0
## Where the sticker's square ends on the plank, left of the words.
const FACE_END := 68.0
const RIM := 0.034
const TAIL := 10.0
## The tail reaches no further than this toward a speaker it had to stand away from, and there is none with the speaker
## this close under the plank's own face.
const TAIL_LONG := 34.0
## The row "Tap to continue" has under the words.
const TAP_ROW := 30.0
const CREAM := Color("fbf0d8")
const TAIL_WOOD := Color("483224")

var words := Label.new()
var margin := Vector4(0, 0, 0, TAIL)
var _tail := Vector2.INF
var _more: Control

func _init(id: String, text: String, mood: String, sticker: Control, taps := false) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var body := Cast.body()
	var faced := Sticker.has(id)
	var left := 74.0 if faced else 22.0
	var wide := minf(body.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT).x + 4.0, WIDE)
	var tall: float = body.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, wide, FONT, -1, Cast.WRAPS).y
	# "Tap to continue" ends at the right and grows leftwards (talk_go_on.gd): a short line is widened so it clears the sticker.
	var least := left + body.get_string_size(PlayerCopy.TALK_GO_ON, HORIZONTAL_ALIGNMENT_LEFT, -1, GoOn.SIZE).x + 46.0 if taps else 0.0
	size = Vector2(maxf(left + wide + 24.0, least), tall + 27.0 + (TAP_ROW if taps else 0.0))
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
	if taps:
		_more = GoOn.new()
		_more.position = Vector2(size.x - 92.0, size.y - 34.0)
		add_child(_more)
	if faced:
		sticker.rim = RIM
		sticker.size = Vector2(FACE, FACE)
		sticker.position = Vector2(FACE_END - FACE, (size.y - (TAP_ROW if taps else 0.0) - FACE) * 0.5 - 6.0)
		sticker.show_speaker(id, mood)
		add_child(sticker)
		margin = Vector4(-sticker.position.x, maxf(-sticker.position.y, 0.0), 0, maxf(sticker.position.y + FACE - size.y, TAIL))
	else: sticker.free()

func wait_for_tap(on: bool, reduced: bool) -> void:
	if _more == null: return
	_more.reduced = reduced
	_more.visible = on

## `at`: the speaker's head, in the plank's own space. The tail leaves the edge nearest it and points there.
func point(at: Vector2) -> void:
	if at.is_equal_approx(_tail): return
	_tail = at
	queue_redraw()

func _draw() -> void:
	if _tail == Vector2.INF: return
	var out := _tail - _tail.clamp(Vector2.ZERO, size)
	if out.length() < 2.0: return
	var down := absf(out.y) * size.x >= absf(out.x) * size.y or absf(out.y) > absf(out.x)
	var along := Vector2(1, 0) if down else Vector2(0, 1)
	var from := Vector2(clampf(_tail.x, 26.0, size.x - 26.0), size.y - 5.0 if out.y > 0.0 else 5.0) if down else Vector2(size.x - 5.0 if out.x > 0.0 else 5.0, clampf(_tail.y, 18.0, size.y - 18.0))
	var tip := from + (_tail - from).limit_length(TAIL + 5.0 if out.length() <= TAIL + 6.0 else TAIL_LONG)
	draw_colored_polygon(PackedVector2Array([from - along * 12.0, from + along * 12.0, tip]), TAIL_WOOD)
