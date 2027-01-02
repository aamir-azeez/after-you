extends Control
## The noise a thing makes, in big letters beside it ("DONG."): its own word, with no speaker, no face and no plank. It bursts out
## tipped to one side, rattles with the noise and is gone. A talk's line is one when its cue names the thing ("of", "beside":
## services/talk_script.gd), so any level can have one for anything that stands in it.
const Cast = preload("res://presentation/talk/talk_cast.gd")
const Motion = preload("res://presentation/kit/motion.gd")
const FONT := 108
const RIM := 26
const INK := Color("ffe08a")
const RIM_INK := Color("5a3418")
const TIP := -7.0
const POP := 0.18
const RATTLE := 0.7
const STAYS := 1.0
const FADE := 0.16
const EDGE := 12.0
## After every camera writer, as talk_bubble.gd's.
const FOLLOW_PRIORITY := 200

var reduced := false
## Where the thing is in this control's parent, or null while it is not in the picture, and the side of it the word stands on
## (1 right, -1 left): it starts there, so it never covers what makes the noise.
var follow: Callable
var side := 1.0
## How many times as big as a word is: for something huge.
var grow := 1.0
## The part of the parent it stays in.
var room: Callable
var _word := Label.new()
var _age := 0.0

func _init(text: String) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = FOLLOW_PRIORITY
	_word.text = text
	_word.add_theme_font_override("font", Cast.heading())
	_word.add_theme_font_size_override("font_size", FONT)
	_word.add_theme_color_override("font_color", INK)
	_word.add_theme_color_override("font_outline_color", RIM_INK)
	_word.add_theme_constant_override("outline_size", RIM)
	_word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_word)
	visible = false

func _process(delta: float) -> void:
	_age += delta
	if _age >= STAYS + FADE:
		queue_free()
		return
	place()

func place() -> void:
	var at: Variant = follow.call()
	visible = at is Vector2
	if not visible: return
	_word.size = _word.get_combined_minimum_size()
	size = _word.size
	pivot_offset = size * 0.5
	var grown := clampf(minf((get_parent() as Control).size.x / 1600.0, (get_parent() as Control).size.y / 720.0), 0.7, 1.4) * grow
	var pop := 1.0 if reduced else Motion.ease("back", clampf(_age / POP, 0.0, 1.0))
	var shake := 0.0 if reduced else maxf(0.0, 1.0 - _age / RATTLE)
	scale = Vector2.ONE * grown * lerpf(0.3, 1.0, pop)
	rotation = deg_to_rad(TIP + 4.0 * shake * sin(_age * 46.0))
	modulate.a = 1.0 - clampf((_age - STAYS) / FADE, 0.0, 1.0)
	# All of it, tipped, inside the picture.
	var half := (Transform2D(deg_to_rad(TIP), Vector2.ZERO) * Rect2(-size * 0.5, size)).size * 0.5 * grown + Vector2.ONE * EDGE
	var inside: Rect2 = room.call()
	var middle := ((at as Vector2) + Vector2(side * half.x, 0.0)).clamp(inside.position + half, inside.end - half)
	position = middle - size * 0.5
