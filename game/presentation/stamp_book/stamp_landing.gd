extends Control
## A new picture stamp landing beside a finish card: a blank page rises in, the rubber stamp comes down on it, squashes
## and leaves its print, short lines and flecks of ink jump off, fade and are gone. It takes no input, and once landed
## draws nothing again.
const StampBook = preload("res://services/stamp_book.gd")
const Look = preload("res://presentation/stamp_book/stamp_look.gd")
const StampArt = preload("res://presentation/letter/stamp_art.gd")
const StampTool = preload("res://presentation/stamp_book/stamp_tool.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

## The page with its cover, in the units of an 812 x 375 screen.
const PAGE := Vector2(126, 142)
const UNIT := 1600.0 / 812.0
const TILT := -5.0
## Room beside the page for the lines, and above it for the stamp on its way down.
const AROUND := 18.0
const ABOVE := 42.0
## The least size the page is drawn at under the card (board units to screen units), else it stands left of the card.
const SMALLEST := 1.0
const PRINT_AT := Vector2(63, 62)
const PRINT_SIDE := 102.0
const TOOL_SIDE := 100.0
const LIFT := 26.0
const WAIT := 0.55
const DROP := 0.16
const CUE := "ending_stamp"

## The strike of a fresh landing: only now has the player seen it land.
signal landed

var _holder: Control
var _page: Control
var _print: Control
var _words: Label
var _tool: TextureRect
var _burst: Control
var _level := ""
var _fresh := false
var _reduced := false
var _soundscape: Node
var _title_font: Font
var _tween: Tween
## () -> Rect2, global: what it stands clear of; unset, the largest panel beside it (the finish card).
var _around := Callable()
## The print is on the paper.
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

## The one way a finish card gets its level's stamp: a new one still to land (StampBook.due), or with `kept` the one
## that already landed beside this card. Null when there is none, or `parent` has it; drawn again, it stands anew.
static func offer(parent: Node, key: String, title_font: Font, reduced: bool, soundscape: Node, kept: bool = false, around: Callable = Callable()) -> Control:
	var held := parent.get_node_or_null("StampLanding")
	if held != null and not held.is_queued_for_deletion():
		held._place.call_deferred()
		return null
	var fresh := StampBook.due(key)
	if not fresh and not kept: return null
	var landing := (load("res://presentation/stamp_book/stamp_landing.gd") as GDScript).new(key.get_slice("@", 0), title_font, fresh, reduced, soundscape) as Control
	landing._around = around
	landing.landed.connect(func() -> void: StampBook.landed(key))
	parent.add_child(landing)
	return landing

func _ready() -> void:
	# Once the card is laid out, so the page can stand beside it.
	get_tree().process_frame.connect(func() -> void: get_tree().process_frame.connect(_build, CONNECT_ONE_SHOT), CONNECT_ONE_SHOT)

func _build() -> void:
	if not is_inside_tree(): return
	# Everything on the page is laid out at one size; the holder scales it to the room there is.
	_holder = _plain(Control.new(), self)
	_page = _plain(Control.new(), _holder)
	_page.name = "StampPage"
	_page.size = PAGE * UNIT
	_page.pivot_offset = _page.size * 0.5
	_page.rotation_degrees = TILT
	_page.accessibility_name = PlayerCopy.STAMP_NEW
	_page.draw.connect(_paint_page)
	var sharp := get_viewport().get_screen_transform().get_scale().x
	_print = Look.stamp(_level, true, PRINT_SIDE * UNIT * 100.0 / StampArt.PRINT, sharp)
	_print.position = PRINT_AT * UNIT - _print.size * 0.5
	_page.add_child(_print)
	_words = Label.new()
	_words.text = PlayerCopy.STAMP_NEW
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_words.add_theme_color_override("font_color", UiTokens.INK)
	_words.add_theme_font_size_override("font_size", int(14.0 * UNIT))
	if _title_font != null: _words.add_theme_font_override("font", _title_font)
	_words.position = Vector2(5, 113) * UNIT
	_words.size = Vector2(116 * UNIT, 0)
	_page.add_child(_words)
	_place()
	var card := _card()
	if card != null and not _around.is_valid(): card.resized.connect(_place)
	if not _fresh:
		down = true
		return
	if _reduced:
		_strike()
		return
	_print.visible = false
	_words.modulate.a = 0.0
	_holder.visible = false
	_tween = create_tween()
	_tween.tween_interval(WAIT)
	_tween.tween_callback(_come_down)

## The page rises in like every card, then the stamp strikes it.
func _come_down() -> void:
	_place()
	_holder.visible = true
	InGameModal.rise(_page)
	var made := StampTool.new()
	_holder.add_child(made)
	_tool = _plain(TextureRect.new(), _holder) as TextureRect
	_tool.name = "StampStrike"
	_tool.texture = made.get_texture()
	_tool.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tool.size = Vector2.ONE * TOOL_SIDE * UNIT
	_tool.pivot_offset = _tool.size * StampTool.foot()
	var rest := PRINT_AT * UNIT - _tool.pivot_offset
	_tool.position = rest - Vector2(0, LIFT * UNIT)
	_tool.scale = Vector2.ONE * 1.12
	_tool.modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_interval(UiTokens.CARD_IN_TIME)
	_tween.tween_property(_tool, "modulate:a", 1.0, 0.1)
	_tween.tween_interval(0.12)
	_tween.tween_property(_tool, "position", rest, DROP).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.parallel().tween_property(_tool, "scale", Vector2.ONE, DROP).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_strike)
	# Contact: the stamp and the page give, and the stamp is held down a moment.
	_tween.tween_property(_tool, "scale", Vector2(1.14, 0.84), 0.06)
	_tween.parallel().tween_property(_page, "scale", Vector2(1.04, 0.95), 0.06)
	_tween.tween_property(_tool, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(_page, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_tool, "position", rest - Vector2(0, LIFT * UNIT), 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(_tool, "modulate:a", 0.0, 0.26).set_ease(Tween.EASE_IN)
	_tween.tween_property(_words, "modulate:a", 1.0, 0.2)
	_tween.parallel().tween_property(_burst_node(), "modulate:a", 0.0, 0.45).set_delay(0.15)
	_tween.tween_callback(_clear_up)

## The print appears on the paper.
func _strike() -> void:
	_print.visible = true
	down = true
	if not _reduced: _burst_node().visible = true
	landed.emit()
	if not is_instance_valid(_soundscape): return
	_soundscape.play_fixed_cue(CUE)
	if _soundscape.has_method("tap_haptic"): _soundscape.tap_haptic()

## The lines and flecks, made hidden before the strike so their fade can be set up.
func _burst_node() -> Control:
	if _burst == null:
		_burst = _plain(Control.new(), _holder)
		_burst.name = "StampBurst"
		_burst.visible = false
		_burst.draw.connect(_paint_burst)
	return _burst

## Nothing that only the landing needed stays.
func _clear_up() -> void:
	for node: Node in _holder.get_children():
		if node != _page: node.queue_free()
	_burst = null
	_tool = null

## Under the card when there is room for it there, else at the bottom left of the card: never over it, and never off
## the screen.
func _place() -> void:
	if not is_instance_valid(_holder): return
	var card := _card()
	var over := Rect2(Vector2(size.x, 0), Vector2.ZERO)
	var clear: Rect2 = _around.call() if _around.is_valid() else (card.get_global_rect() if card != null else Rect2())
	if clear.has_area():
		over = clear
		over.position -= global_position
	var wide := PAGE.x + AROUND * 2.0
	var tall := PAGE.y + ABOVE + 8.0
	var most := UNIT * (1.0 if size.x >= size.y * 2.0 else 0.85)
	var k := minf(most, (size.y - over.end.y - 8.0) / tall)
	var at: Vector2
	if clear.has_area() and k >= SMALLEST and not _around.is_valid():
		at = Vector2(clampf(over.get_center().x - PAGE.x * k * 0.5, AROUND * k, size.x - (PAGE.x + AROUND) * k), over.end.y + ABOVE * k)
	else:
		k = minf(most, (over.position.x - 8.0) / wide)
		at = Vector2(maxf(AROUND * k, over.position.x - (PAGE.x + AROUND) * k - 8.0), size.y - (PAGE.y + 14.0) * k)
	_holder.scale = Vector2.ONE * (k / UNIT)
	_holder.position = at

## The finish card: the largest panel showing beside this.
func _card() -> Control:
	var best: Control = null
	for node: Node in get_parent().find_children("*", "PanelContainer", true, false):
		var panel := node as PanelContainer
		if panel.is_visible_in_tree() and not panel.is_queued_for_deletion() and (best == null or panel.get_global_rect().get_area() > best.get_global_rect().get_area()):
			best = panel
	return best

static func _plain(control: Control, parent: Node) -> Control:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(control)
	return control

func _paint_page() -> void:
	Look.cover(_page, Rect2(Vector2.ZERO, PAGE * UNIT), UNIT * 0.7)
	Look.paper(_page, Rect2(Vector2(5, 5) * UNIT, Vector2(116, 132) * UNIT), UNIT * 0.8, 1)

func _paint_burst() -> void:
	# [from, to] round the page, in board units from its corner.
	for line: Array in [[Vector2(-7, 26), Vector2(-17, 20)], [Vector2(-10, 69), Vector2(-17, 69)], [Vector2(-6, 118), Vector2(-16, 126)], [Vector2(132, 30), Vector2(142, 24)], [Vector2(136, 80), Vector2(143, 81)], [Vector2(131, 120), Vector2(141, 128)]]:
		_burst.draw_line(line[0] * UNIT, line[1] * UNIT, UiTokens.CREAM, 3.0 * UNIT, true)
		for end: Vector2 in line: _burst.draw_circle(end * UNIT, 1.5 * UNIT, UiTokens.CREAM, true, -1.0, true)
	for spot: Array in [[16, 17, 2.4], [12, 28, 1.3], [109, 105, 2.2], [112, 93, 1.2], [18, 106, 1.5], [106, 13, 1.6]]:
		_burst.draw_circle(Vector2(spot[0], spot[1]) * UNIT, spot[2] * UNIT, StampArt.INK, true, -1.0, true)
