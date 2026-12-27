extends Control
## A new picture stamp landing beside a finish card: its page comes down with a thump, then short lines jump off it and
## ink is flicked onto the paper. It takes no input and, once down, draws nothing again.
const Look = preload("res://presentation/stamp_book/stamp_look.gd")
const StampArt = preload("res://presentation/letter/stamp_art.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

## The page with its cover, in the units of an 812 x 375 screen.
const PAGE := Vector2(126, 142)
const UNIT := 1600.0 / 812.0
const TILT := -5.0
## Room for the lines around the page.
const AROUND := 18.0
const WAIT := 0.55
const DROP := 0.22
const CUE := "ending_stamp"

## The thump of a fresh landing: only now has the player seen it land.
signal landed

var _page: Control
var _lines: Control
var _k := UNIT
var _level := ""
var _fresh := false
var _reduced := false
var _soundscape: Node
var _title_font: Font
var _tween: Tween
## Down and still: a test and a capture wait for it.
var down := false

## `fresh`: it lands now, with its sound; else it is simply there (the card drawn again).
func _init(level: String, title_font: Font, fresh: bool, reduced: bool, soundscape: Node) -> void:
	name = "StampLanding"
	_level = level
	_title_font = title_font
	_fresh = fresh
	_reduced = reduced
	_soundscape = soundscape
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	# Once the card is laid out, so the page can stand beside it.
	get_tree().process_frame.connect(func() -> void: get_tree().process_frame.connect(_place, CONNECT_ONE_SHOT), CONNECT_ONE_SHOT)

## Left of the card when there is room, else over its top left corner.
func _place() -> void:
	if not is_inside_tree(): return
	var card := _card_rect()
	var free := (card.position.x if card.has_area() else size.x) - 16.0
	var needed := (PAGE.x + AROUND * 2.0) * UNIT
	# Smaller on a squarer screen, where the level comes closer to the card.
	_k = UNIT * clampf(free / needed, 0.55, 1.0 if size.x >= size.y * 2.0 else 0.85)
	var span := PAGE * _k
	var middle := Vector2(maxf(span.x * 0.5 + 8.0, free - span.x * 0.5 - AROUND * _k), clampf(size.y * (0.34 if size.x >= size.y * 2.0 else 0.28), span.y * 0.5 + AROUND * _k, size.y - span.y * 0.5 - 8.0))
	_page = Control.new()
	_page.name = "StampPage"
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.size = span
	_page.position = middle - span * 0.5
	_page.pivot_offset = span * 0.5
	_page.rotation_degrees = TILT
	_page.accessibility_name = PlayerCopy.STAMP_NEW
	_page.draw.connect(_paint_page)
	add_child(_page)
	var sharp := get_viewport().get_screen_transform().get_scale().x
	var stamp := Look.stamp(_level, true, 102.0 * _k * 100.0 / StampArt.PRINT, sharp)
	stamp.position = Vector2(63, 62) * _k - stamp.size * 0.5
	stamp.rotation_degrees = 7.0 - float(StampArt.PRINTS.get(_level, [0])[0])
	_page.add_child(stamp)
	var words := Label.new()
	words.text = PlayerCopy.STAMP_NEW
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.add_theme_color_override("font_color", UiTokens.INK)
	words.add_theme_font_size_override("font_size", int(13.0 * _k))
	if _title_font != null: words.add_theme_font_override("font", _title_font)
	words.position = Vector2(5, 114) * _k
	words.size = Vector2(116 * _k, 0)
	_page.add_child(words)
	_lines = Control.new()
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.position = _page.position
	_lines.draw.connect(_paint_lines)
	add_child(_lines)
	if not _fresh:
		down = true
		return
	_lines.visible = false
	if _reduced:
		_thump()
		return
	_page.modulate.a = 0.0
	_page.scale = Vector2.ONE * 1.7
	_tween = create_tween()
	_tween.tween_interval(WAIT)
	_tween.tween_property(_page, "modulate:a", 1.0, 0.06)
	_tween.parallel().tween_property(_page, "scale", Vector2.ONE, DROP).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_thump)
	_tween.tween_property(_page, "scale", Vector2.ONE * 0.95, 0.06)
	_tween.tween_property(_page, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _thump() -> void:
	_lines.visible = true
	down = true
	landed.emit()
	if not is_instance_valid(_soundscape): return
	_soundscape.play_fixed_cue(CUE)
	if _soundscape.has_method("tap_haptic"): _soundscape.tap_haptic()

## The finish card: the largest panel showing beside this.
func _card_rect() -> Rect2:
	var best := Rect2()
	for node: Node in get_parent().find_children("*", "PanelContainer", true, false):
		var panel := node as PanelContainer
		if panel.is_visible_in_tree() and not panel.is_queued_for_deletion() and panel.get_global_rect().get_area() > best.get_area():
			best = panel.get_global_rect()
	if best.has_area(): best.position -= global_position
	return best

func _paint_page() -> void:
	Look.cover(_page, Rect2(Vector2.ZERO, PAGE * _k), _k * 0.7)
	Look.paper(_page, Rect2(Vector2(5, 5) * _k, Vector2(116, 132) * _k), _k * 0.8, 1)

func _paint_lines() -> void:
	# [from, to] round the page, in board units from its corner.
	for line: Array in [[Vector2(-9, 15), Vector2(-22, 7)], [Vector2(-12, 69), Vector2(-28, 69)], [Vector2(-7, 125), Vector2(-20, 134)], [Vector2(37, -12), Vector2(31, -25)], [Vector2(97, -16), Vector2(103, -28)]]:
		_lines.draw_line(line[0] * _k, line[1] * _k, UiTokens.CREAM, 3.0 * _k, true)
		for end: Vector2 in line: _lines.draw_circle(end * _k, 1.5 * _k, UiTokens.CREAM, true, -1.0, true)
	for spot: Array in [[16, 17, 2.4], [12, 28, 1.3], [109, 105, 2.2], [112, 93, 1.2], [18, 106, 1.5], [106, 13, 1.6]]:
		_lines.draw_circle(Vector2(spot[0], spot[1]) * _k, spot[2] * _k, StampArt.INK, true, -1.0, true)
