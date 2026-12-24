extends Button
## The HUD's one ability button (presentation/chapter_controls.gd): a round
## button in the stick's look with the worn ability's mark, and its rest as a
## dark sweep that shrinks back to ready (show_ability). Drawn, so it needs no
## art per ability; a lifesaver only shows whether it is ready (it is never
## tapped: it saves the pip by itself).
const TapReach = preload("res://presentation/kit/tap_reach.gd")
const Catalog = preload("res://services/ability_catalog.gd")
const SIDE := 72.0
const KNOB := Color("dce8cb")
const BACK := Color(0.06, 0.14, 0.15, 0.55)
const REST := Color(0.02, 0.06, 0.07, 0.6)
const HINT_SECONDS := 0.9
const NUDGE := 5.0
const BADGE := 8.0

var ability_id := ""
## 0 ready, up to 1 just used.
var resting := 0.0
## Lit while the pip dozes from Sleep: a tap wakes it.
var dozing := false
## Lit while a Throw's aim is open: the button is its cancel (a cross), and a tap backs out.
var cancelling := false
## 1 just after a tap with no item to throw, down to 0 (hint_item).
var hint := 0.0
var _hint_tween: Tween
var _hint_reduced := false

func _init() -> void:
	name = "Ability"
	flat = true
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(SIDE, SIDE)
	visible = false

## Shows the worn `id` resting `rest` (0 to 1); `usable`: a tap does something now.
func show_ability(id: String, rest: float, usable: bool, doze: bool = false, cancel: bool = false) -> void:
	var changed := id != ability_id or not is_equal_approx(rest, resting) or doze != dozing or cancel != cancelling or disabled == usable
	ability_id = id
	resting = clampf(rest, 0.0, 1.0)
	dozing = doze
	cancelling = cancel
	disabled = not usable
	visible = Catalog.has(id)
	if changed: queue_redraw()

## A tap that needs an item and holds none: the whole button nudges side to side and a small
## item badge pulses once on its corner, then both fade (1 just tapped, down to 0). The rule
## and the cue are the screen's (ability_turn.gd refuse_without_item); this is only the look.
func hint_item(reduced: bool) -> void:
	if _hint_tween != null: _hint_tween.kill()
	_hint_reduced = reduced
	_hint_tween = create_tween()
	_hint_tween.tween_method(_set_hint, 1.0, 0.0, HINT_SECONDS)

func _set_hint(value: float) -> void:
	hint = value
	queue_redraw()

func _draw() -> void:
	var nudge := 0.0 if hint <= 0.0 or _hint_reduced else sin(hint * TAU * 3.0) * NUDGE * hint
	draw_set_transform(Vector2(nudge, 0.0))
	_draw_button()
	draw_set_transform(Vector2.ZERO)
	if hint > 0.0: _draw_item_badge()

## A small ball on the button's top corner, swelling once as it fades in and out.
func _draw_item_badge() -> void:
	var at := size * 0.5 + Vector2(1.0, -1.0) * (minf(size.x, size.y) * 0.5 - 4.0) * 0.78
	var swell := 1.0 if _hint_reduced else 1.0 + 0.45 * sin((1.0 - hint) * PI)
	var fade := minf(1.0, hint * 4.0)
	var r := BADGE * swell
	draw_circle(at, r + 3.0, Color(BACK, 0.9 * fade))
	draw_arc(at, r + 3.0, 0.0, TAU, 24, Color(KNOB, fade), 2.0, true)
	draw_circle(at, r, Color(KNOB, fade))
	draw_circle(at + Vector2(-r * 0.3, -r * 0.3), r * 0.3, Color(1, 1, 1, 0.7 * fade))

func _draw_button() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 2.0
	draw_circle(center, radius, BACK)
	if resting > 0.0:
		var points := PackedVector2Array([center])
		var steps := maxi(4, int(48.0 * resting))
		for index in range(steps + 1):
			var angle := -PI * 0.5 + TAU * resting * float(index) / float(steps)
			points.append(center + Vector2(cos(angle), sin(angle)) * radius)
		draw_colored_polygon(points, REST)
	var ready := resting <= 0.0
	draw_arc(center, radius - 1.0, 0.0, TAU, 64, Color(KNOB, 0.85 if ready or dozing or cancelling else 0.3), 3.0 if dozing or cancelling else 2.0, true)
	if cancelling:
		# A cross, as the aim draws a throw that would be lost.
		var arm := radius * 0.3
		draw_line(center + Vector2(-arm, -arm), center + Vector2(arm, arm), KNOB, 3.0, true)
		draw_line(center + Vector2(-arm, arm), center + Vector2(arm, -arm), KNOB, 3.0, true)
		return
	_glyph(center, radius * 0.5, Color(KNOB, 1.0 if ready or dozing else 0.45))

func _glyph(center: Vector2, r: float, ink: Color) -> void:
	match ability_id:
		Catalog.SLEEP:
			# A crescent moon.
			draw_circle(center, r, ink)
			draw_circle(center + Vector2(r * 0.45, -r * 0.3), r * 0.8, Color(BACK, 1.0))
		Catalog.SWAP:
			# Two arrows chasing round.
			for half in [0.0, PI]:
				draw_arc(center, r, half + 0.35, half + PI - 0.35, 16, ink, 3.0, true)
				var tip := center + Vector2.from_angle(half + PI - 0.35) * r
				var along := Vector2.from_angle(half + PI - 0.35 + PI * 0.5)
				_head(tip, along, r * 0.42, ink)
		Catalog.THROW:
			# A dotted arc with an arrowhead, as the throw marks draw it.
			var from := center + Vector2(-r, r * 0.6)
			var to := center + Vector2(r, r * 0.6)
			for index in range(6):
				var t := float(index) / 6.0
				draw_circle(from.lerp(to, t) + Vector2(0, -sin(t * PI) * r * 1.3), 2.4, ink)
			_head(to, Vector2(0.45, 0.9).normalized(), r * 0.42, ink)
		Catalog.LIFESAVER:
			# A ring buoy.
			draw_arc(center, r * 0.78, 0.0, TAU, 32, ink, r * 0.42, true)
			for index in range(4):
				var at := Vector2.from_angle(PI * 0.25 + PI * 0.5 * index)
				draw_line(center + at * r * 0.5, center + at * r * 1.05, BACK, 3.0, true)

func _head(tip: Vector2, along: Vector2, length: float, ink: Color) -> void:
	var back := tip - along * length
	var side := along.orthogonal() * length * 0.6
	draw_colored_polygon(PackedVector2Array([tip, back + side, back - side]), ink)

func _has_point(point: Vector2) -> bool:
	return TapReach.covers(self, point)
