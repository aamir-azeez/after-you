extends "res://presentation/kit/tap_button.gd"
## The HUD's Jump button, only on levels whose gravity lets pips jump (core/physical/low_gravity.gd): a round button in
## the action button's colours, over the action button where the thumb rests. It jumps as the finger goes down.
const ICON := preload("res://assets/ui/jump.svg")
const SIDE := 104.0
const FACE := Color("eceddb")
const PRESSED := Color("c9d6b4")
const INK := Color("1f4a41")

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
	var ink := Color(INK, 0.45 if full else 1.0)
	draw_circle(center + Vector2(0, 3), radius, Color(0, 0, 0, 0.22), true, -1.0, true)
	draw_circle(center, radius, PRESSED if button_pressed else Color(FACE, 0.6 if full else 1.0), true, -1.0, true)
	draw_arc(center, radius - 5.0, 0.0, TAU, 64, Color(ink, ink.a * 0.18), 2.0, true)
	var side := radius * 1.3
	draw_texture_rect(ICON, Rect2(center - Vector2(side * 0.5, side * 0.62), Vector2.ONE * side), false, ink)
	var font := get_theme_default_font()
	draw_string(font, center + Vector2(-radius, radius * 0.66), accessibility_name, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, 17, ink)
