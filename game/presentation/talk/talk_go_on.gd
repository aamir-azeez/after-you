extends Control
## "Tap to continue" with its small bobbing arrow, the same in every look.
const Cast = preload("res://presentation/talk/talk_cast.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
## Reduce motion: the arrow stands still.
var reduced := false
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
	draw_string_outline(_font, Vector2(-118, 6), PlayerCopy.TALK_GO_ON, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, Color(0.08, 0.05, 0.03, 0.45))
	draw_string(_font, Vector2(-118, 6), PlayerCopy.TALK_GO_ON, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.99, 0.9, 0.72, 0.95))
	var y := 1.0 + sin(_time * 5.0) * 2.5
	draw_colored_polygon(PackedVector2Array([Vector2(58, y - 6), Vector2(76, y - 6), Vector2(67, y + 5)]), Color("ffd27a"))
