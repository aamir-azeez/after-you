extends Button
## The HUD's Jump button, only on levels whose gravity lets pips jump (core/physical/low_gravity.gd): a round button in
## the stick's look, over the action button where the thumb rests. It jumps as the finger goes down.
const ICON := preload("res://assets/ui/jump.svg")
const SIDE := 92.0
const KNOB := Color("dce8cb")
const BACK := Color(0.06, 0.14, 0.15, 0.55)
const PRESSED := Color("386a5e")

## Faded while the pip's hands are full (a tap still says why).
var full := false

func _init() -> void:
	name = "Jump"
	flat = true
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	custom_minimum_size = Vector2(SIDE, SIDE)
	accessibility_name = "Jump"

func show_full(value: bool) -> void:
	if value == full: return
	full = value
	queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 2.0
	var ink := Color(KNOB, 0.4 if full else 1.0)
	draw_circle(center, radius, PRESSED if button_pressed else BACK)
	draw_arc(center, radius - 1.0, 0.0, TAU, 64, Color(ink, ink.a * 0.85), 2.5, true)
	var side := radius * 1.05
	draw_texture_rect(ICON, Rect2(center - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, ink)
