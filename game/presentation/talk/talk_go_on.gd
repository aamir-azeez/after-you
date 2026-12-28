extends Control
## "Tap to continue" with its small bobbing arrow, the same in every look.
const Cast = preload("res://presentation/talk/talk_cast.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
## In the talk's 1600 by 720 box: no smaller than the hints of a turn, even on a small phone.
const SIZE := 26
## Reduce motion: the arrow stands still.
var reduced := false
## On light paper: dark letters, with no edge round them.
var on_paper := false
var _font := Cast.body()
var _time := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

func _process(delta: float) -> void:
	if reduced or not is_visible_in_tree(): return
	_time += delta
	queue_redraw()

func _draw() -> void:
	# The words end where they did and grow leftwards; the arrow stays by them.
	var at := Vector2(46.0 - _font.get_string_size(PlayerCopy.TALK_GO_ON, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x, 6)
	if not on_paper: draw_string_outline(_font, at, PlayerCopy.TALK_GO_ON, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 6, Color(0.08, 0.05, 0.03, 0.45))
	draw_string(_font, at, PlayerCopy.TALK_GO_ON, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, UiTokens.INK if on_paper else Color(0.99, 0.9, 0.72, 0.95))
	var y := -2.0 + sin(_time * 5.0) * 2.5
	draw_colored_polygon(PackedVector2Array([Vector2(58, y - 7), Vector2(78, y - 7), Vector2(68, y + 6)]), UiTokens.INK if on_paper else Color("ffd27a"))
