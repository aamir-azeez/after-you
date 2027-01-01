extends Control
## The everyday talk: a wood plank low on the screen, the speaker's sticker standing over its top edge, their name on a
## painted tag, the reply planks to its right. Laid out in a 1600 by 720 box (talk_view.gd scales it). Presentation only.
const Plank = preload("res://presentation/talk/talk_plank.gd")
const Cast = preload("res://presentation/talk/talk_cast.gd")
const Answers = preload("res://presentation/talk/talk_answers.gd")
const GoOn = preload("res://presentation/talk/talk_go_on.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const CREAM := Color("fdf1d8")
const LEFT := 160.0
const TALL := 168.0
const BOTTOM := 18.0
const WIDE_WITH_ANSWERS := 926.0
const WIDE_ALONE := 1060.0
const STICKER := 264.0
## Where the words start, from the plank's left edge: past one sticker, past the two pips who say it together, and with none.
const PAST_STICKER := 200.0
const PAST_BOTH := 236.0
const NO_STICKER := 54.0
## Where the sticker stands, from the screen's left edge: its drawings fill their square, sparkles and all, so the whole
## square stays short of the words.
const STICKER_LEFT := LEFT + PAST_STICKER - STICKER - 6.0
const HIDDEN_DROP := 330.0
const RISE := 0.45
const FALL := 0.3
const WORDS := 31
## A line that is one of several hints ("count": [which, of how many]) says so on its name plate, away from the tap to go
## on: "1 of 2".
const COUNT_SIZE := 25

var reduced := false
var sticker: Control
## () -> {slot: the name of its player} (talk_cast.gd who()).
var players: Callable
var words := Label.new()
var answers := Answers.new()
var _root := Control.new()
var _plank: Control = Plank.new(Plank.DARK, 24.0, 3.0)
var _tab: Control = Plank.new(Plank.paint(Color("4d7a3a")), 12.0, 9.0)
var _tab_text := Label.new()
var _more := GoOn.new()
var _count := Label.new()
var _heading := Cast.heading()
var _up := 0.0
var _open := false
var _wide := WIDE_ALONE
var _asked := false
## The camera is still on its way: no plank yet, so it never stands there empty.
var _waiting := false

func _init(sticker_: Control) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1600, 720)
	sticker = sticker_
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.add_child(_plank)
	_tab.pegs = true
	_tab.lift = 4.0
	_root.add_child(_tab)
	_tab_text.add_theme_font_override("font", _heading)
	_tab_text.add_theme_font_size_override("font_size", 28)
	_tab_text.add_theme_color_override("font_color", Color("fff6e2"))
	_tab_text.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	_tab_text.add_theme_constant_override("shadow_offset_y", 2)
	_tab_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tab_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tab.add_child(_tab_text)
	words.add_theme_font_override("font", Cast.body())
	words.add_theme_color_override("font_color", CREAM)
	words.add_theme_color_override("font_shadow_color", Color(0.1, 0.04, 0, 0.6))
	words.add_theme_constant_override("shadow_offset_y", 2)
	words.add_theme_constant_override("line_spacing", 2)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_root.add_child(words)
	_root.add_child(_more)
	_count.name = "HintCount"
	_count.add_theme_font_override("font", Cast.body())
	_count.add_theme_font_size_override("font_size", COUNT_SIZE)
	_count.add_theme_color_override("font_color", CREAM)
	_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tab.add_child(_count)
	_root.add_child(answers)
	_root.add_child(sticker)
	sticker.size = Vector2(STICKER, STICKER)
	sticker.position = Vector2(STICKER_LEFT, 720.0 - BOTTOM - 14.0 - STICKER)
	_place()

## Where the plank and the sticker on it are when they are up.
func place() -> Rect2:
	return Rect2(sticker.position, sticker.size).merge(Rect2(LEFT, 720.0 - BOTTOM - TALL, WIDE_ALONE, TALL))

## Where so many answers come up.
func answers_place(many: int) -> Rect2:
	return Rect2(answers.position + Vector2(0, answers.size.y - Answers.height(many)), Vector2(Answers.WIDE, Answers.height(many)))

## `count`: [which line this is, of how many], or [] for none.
func say(id: String, mood: String, text: String, replies: Array, count: Array = []) -> void:
	var who := Cast.who(id, players.call() if players.is_valid() else {})
	_open = true
	# The name, the face and the first words change together.
	sticker.show_speaker(id, mood)
	_asked = not replies.is_empty()
	_count.visible = not count.is_empty()
	if _count.visible: _count.text = PlayerCopy.HINT_COUNT % [int(count[0]), int(count[1])]
	_more.visible = false
	answers.close()
	if _up <= 0.0: _wide = _wide_to(_asked)
	_tab.recolour(Plank.paint(who.tag))
	_tab_text.text = who.name
	_tab.visible = not str(who.name).is_empty()
	words.text = text
	words.visible_characters = 0
	_fit()

func hold(on: bool) -> void:
	_waiting = on

func _rising() -> bool:
	return _open and not _waiting

## The plank stands in its place, so a new speaker's words start at once.
func landed() -> bool:
	return _up >= 1.0 and not _waiting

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

## Gone now if it was going down (talk_view.gd cut()).
func end_shut() -> void:
	if _open: return
	_up = 0.0
	_place()

func shown() -> bool:
	return _open

func _wide_to(asking: bool) -> float:
	return WIDE_WITH_ANSWERS if asking else WIDE_ALONE

## A longer line (a long name in it) goes a little smaller instead of over the edge.
func _fit() -> void:
	words.add_theme_font_size_override("font_size", Cast.fitted(words.get_theme_font("font"), words.text, Vector2(_wide_to(_asked) - _text_left() - 50.0, 96.0), WORDS, 22))

## With no sticker (a card on the wall) the words start at the plank's own edge.
func _text_left() -> float:
	if not sticker.has(sticker.who): return NO_STICKER
	return PAST_BOTH if sticker.who == "both" else PAST_STICKER

func _process(delta: float) -> void:
	_up = move_toward(_up, 1.0 if _rising() else 0.0, delta / (0.12 if reduced else (RISE if _rising() else FALL)))
	_wide = _wide_to(_asked) if reduced else lerpf(_wide, _wide_to(_asked), 1.0 - exp(-delta * 12.0))
	_place()

func _place() -> void:
	_root.visible = _up > 0.001
	if not _root.visible: return
	if reduced:
		_root.position.y = 0.0
		_root.modulate.a = _up
	else:
		var back := 1.0 + 1.9 * pow(_up - 1.0, 3) + 0.9 * pow(_up - 1.0, 2) if _rising() else _up * _up
		_root.position.y = (1.0 - back) * HIDDEN_DROP
	var top := 720.0 - BOTTOM - TALL
	var left := _text_left()
	_plank.position = Vector2(LEFT, top)
	_plank.size = Vector2(_wide, TALL)
	_tab.position = Vector2(LEFT + left - 4.0, top - 24.0)
	var named := maxf(150.0, _heading.get_string_size(_tab_text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x + 72.0)
	# The plate grows to the right for the hint's count.
	var counted := 0.0
	if _count.visible:
		var words_wide := Cast.body().get_string_size(_count.text, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNT_SIZE).x
		_count.position = Vector2(named - 18.0, 0)
		_count.size = Vector2(words_wide, 48.0)
		# Clear of the plate's right peg.
		counted = _count.position.x + words_wide + 46.0 - named
	_tab.size = Vector2(named + counted, 48.0)
	_tab.rotation = deg_to_rad(-1.2)
	_tab_text.size = Vector2(named, 48.0)
	_tab_text.position = Vector2(0, -2)
	words.position = Vector2(LEFT + left, top + 38.0)
	words.size = Vector2(_wide - left - 34.0, 92.0)
	_more.position = Vector2(LEFT + _wide - 112.0, 720.0 - BOTTOM - 30.0)
	answers.position = Vector2(LEFT + WIDE_WITH_ANSWERS + 30.0, 0.0)
	answers.size = Vector2(Answers.WIDE, 720.0 - BOTTOM - (TALL - Answers.height(2)) * 0.5)
