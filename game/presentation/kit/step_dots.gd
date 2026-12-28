extends Control
## The dots of a list of steps: filled for the ones heard, a ring for each still to come (Elder's hints, on his button and
## on the talk's name plate).
var _filled := 0
var _total := 0
var _radius := 0.0
var _apart := 0.0
var _ink := Color.WHITE

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## `filled` of `total` dots of `radius`, their centres `apart`.
func show_steps(filled: int, total: int, radius: float, apart: float, ink: Color) -> void:
	_filled = filled
	_total = total
	_radius = radius
	_apart = apart
	_ink = ink
	custom_minimum_size = Vector2(maxf(total - 1, 0) * apart + radius * 2.0, radius * 2.0) if total > 0 else Vector2.ZERO
	size = custom_minimum_size
	queue_redraw()

func filled() -> int:
	return _filled

func total() -> int:
	return _total

func _draw() -> void:
	for index in _total:
		var at := Vector2(_radius + index * _apart, size.y * 0.5)
		if index < _filled: draw_circle(at, _radius, _ink, true, -1.0, true)
		else: draw_circle(at, _radius - 1.5, Color(_ink, 0.55), false, 3.0, true)
