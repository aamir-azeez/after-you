extends Control
## The stamp book: one open book with every level at once, two pages of names, each with its stamp or the dimple waiting
## for it. It rises in as every card does while its pages spread from the fold, and closes the same way. Drawn when it
## opens and when the screen changes, never otherwise. The sizes are those of an 812 x 375 screen, scaled to the room
## there is, the book right under its title; a squarer screen gets taller pages.
const PageFrame = preload("res://presentation/kit/page_frame.gd")
const PageMargin = preload("res://presentation/kit/page_margin.gd")
const ShopKit = preload("res://presentation/kit/shop_kit.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const StampBook = preload("res://services/stamp_book.gd")
const StampArt = preload("res://presentation/letter/stamp_art.gd")
const Look = preload("res://presentation/stamp_book/stamp_look.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const ToastSpot = preload("res://presentation/toast_spot.gd")

const BOOK := Vector2(764, 312)
const PAGE_WIDE := 360.0
## The tallest the book grows on a squarer screen.
const TALLEST := 372.0
## The smallest a level's name is drawn (about 12 points on a small phone).
const NAME_SIZE := 24
## Seconds the pages take to spread from the fold (the letter's flip) and how narrow they start.
const SPREAD := 0.28
const FOLDED := 0.04
const NAME_INK := UiTokens.INK
const NAME_WAITING := Color("6d6a55")
const DIMPLE := Color("ebe3cc")
const DIMPLE_EDGE := Color("d6ccae")
const DIMPLE_LIP := Color("fffdf4")
## Each stamp sits a little off its place, as pressed by hand.
const JITTER := [Vector2(-3, 1), Vector2(4, -2), Vector2(0, 3), Vector2(3, 2), Vector2(-4, -1), Vector2(2, 0)]

var back_button: Button
## [{"level": id, "title": the chapter's name, "cleared": whether it is}] in the order the book lists them.
var _levels: Array = []
var _book: Control
var _stamps: Array[Control] = []
var _names: Array[Label] = []
var _grain: Texture2D
var _title_font: Font
## The page without its backdrop: what rises in and sinks away. No container holds it (one would undo the motion).
var _sheet: Control
var _soundscape: Node
var _closing := false
## How many times the book was painted (a test reads it: never while nothing changes).
var painted := 0

func _init(title_font: Font, levels: Array, back: Callable, soundscape: Node = null) -> void:
	name = "StampBook"
	_soundscape = soundscape
	_levels = levels
	_title_font = title_font
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	SafeArea.backdrop(self).draw.connect(_stars)
	ToastSpot.quiet_while(self)
	var margin := PageMargin.new(22, 16)
	_sheet = margin
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	margin.add_child(outer)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	outer.add_child(header)
	back_button = PageFrame.back_square("StampBookBack", "Back", _leave.bind(back))
	header.add_child(back_button)
	var title := ShopKit.text(PlayerCopy.STAMP_BOOK, 40, UiTokens.CREAM)
	title.name = "StampBookTitle"
	if title_font != null: title.add_theme_font_override("font", title_font)
	header.add_child(title)
	# The pages spread inside this room: a container would undo their scale.
	var room := Control.new()
	room.size_flags_vertical = Control.SIZE_EXPAND_FILL
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(room)
	_book = Control.new()
	_book.name = "StampBookPages"
	_book.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book.draw.connect(_paint)
	_book.resized.connect(_lay_out)
	room.add_child(_book)
	for entry: Dictionary in _levels:
		var label := Label.new()
		label.name = "Name_" + str(entry.level).replace("-", "_")
		label.text = str(entry.title)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.max_lines_visible = 2
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if title_font != null: label.add_theme_font_override("font", title_font)
		var kind := StampBook.stamp(entry.level, entry.cleared)
		label.set_meta(&"stamp", kind)
		label.accessibility_name = label.text if kind == StampBook.EMPTY else "%s, %s" % [label.text, PlayerCopy.DUEL_FINISHED]
		label.add_theme_color_override("font_color", NAME_WAITING if kind == StampBook.EMPTY else NAME_INK)
		label.add_theme_constant_override("line_spacing", 0)
		_book.add_child(label)
		_names.append(label)

func _ready() -> void:
	_cue("ui_letter_unfold")
	if not InGameModal.motion_on(): return
	InGameModal.rise_in(_sheet)
	_book.scale.x = FOLDED
	create_tween().tween_property(_book, "scale:x", 1.0, SPREAD).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

## The pages fold together and the page sinks away, then `back` leaves. A second tap meanwhile does nothing.
func _leave(back: Callable) -> void:
	if _closing: return
	_closing = true
	_cue("ui_letter_flap")
	if not InGameModal.motion_on():
		back.call()
		return
	var fold := create_tween()
	fold.tween_property(_book, "scale:x", FOLDED, SPREAD).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	fold.parallel().tween_property(_sheet, "modulate:a", 0.0, UiTokens.CARD_IN_FADE).set_delay(SPREAD - UiTokens.CARD_IN_FADE)
	fold.parallel().tween_property(_sheet, "offset_transform_position:y", UiTokens.CARD_RISE, SPREAD).set_ease(Tween.EASE_IN)
	fold.tween_callback(back)

func _cue(key: String) -> void:
	if is_instance_valid(_soundscape): _soundscape.play_fixed_cue(key)

func _notification(what: int) -> void:
	# The screen's pixels may have changed without its own size changing.
	if what == NOTIFICATION_APPLICATION_RESUMED and is_instance_valid(_book): _book.queue_redraw()

## Where the book's top left corner is in its room, and how large a board unit is.
func _scale() -> Dictionary:
	var k := maxf(0.1, minf(_book.size.x / BOOK.x, _book.size.y / BOOK.y))
	var tall := clampf(_book.size.y / k, BOOK.y, TALLEST)
	return {"k": k, "tall": tall, "at": Vector2(floorf((_book.size.x - BOOK.x * k) * 0.5), 0.0)}

## Each page holds half the levels: three across and two down, more of each when there are more levels.
func _grid() -> Dictionary:
	var per_page := maxi(1, ceili(_levels.size() / 2.0))
	var rows := 2 if per_page <= 8 else 3
	var columns := maxi(3, ceili(float(per_page) / rows))
	var cell := Vector2(PAGE_WIDE / columns, (float(_scale().tall) - 20.0) / rows)
	return {"per_page": per_page, "columns": columns, "cell": cell, "side": minf(100.0, minf(cell.x - 18.0, cell.y - 44.0))}

## The top left of level `index`'s cell, in board units from the book's corner.
func _cell(index: int, grid: Dictionary) -> Vector2:
	var page: int = index / int(grid.per_page)
	var place: int = index % int(grid.per_page)
	return Vector2(16.0 + page * 374.0, 14.0) + Vector2(place % int(grid.columns), place / int(grid.columns)) * Vector2(grid.cell)

func _lay_out() -> void:
	var fit := _scale()
	var k: float = fit.k
	var grid := _grid()
	var cell: Vector2 = grid.cell
	var side: float = grid.side
	var sharp := get_viewport().get_screen_transform().get_scale().x if is_inside_tree() else 1.0
	for stamp: Control in _stamps:
		_book.remove_child(stamp)
		stamp.queue_free()
	_stamps.clear()
	for index in range(_levels.size()):
		var entry: Dictionary = _levels[index]
		var label := _names[index]
		var kind: String = label.get_meta(&"stamp")
		var corner := _cell(index, grid)
		if kind != StampBook.EMPTY:
			var stamp := Look.stamp(entry.level, kind == StampBook.PICTURE, side * k * 100.0 / StampArt.PRINT, sharp)
			stamp.name = "Stamp_" + str(entry.level).replace("-", "_")
			var middle: Vector2 = corner + Vector2(cell.x * 0.5, side * 0.5) + JITTER[(index * 5) % JITTER.size()]
			stamp.position = fit.at + middle * k - stamp.size * 0.5
			_book.add_child(stamp)
			_stamps.append(stamp)
		var font_size := maxi(NAME_SIZE, int(14.0 * k))
		label.add_theme_font_size_override("font_size", font_size)
		label.position = fit.at + (corner + Vector2(1.0, side + 3.0)) * k
		label.size = Vector2((cell.x - 2.0) * k, 0)
	_book.pivot_offset = Vector2(_book.size.x * 0.5, float(fit.tall) * k * 0.5)
	_book.queue_redraw()

func _paint() -> void:
	painted += 1
	var fit := _scale()
	var k: float = fit.k
	var at: Vector2 = fit.at
	var place := func(x: float, y: float, w: float, h: float) -> Rect2: return Rect2(at + Vector2(x, y) * k, Vector2(w, h) * k)
	var tall: float = fit.tall
	Look.cover(_book, place.call(0, 0, BOOK.x, tall), k)
	Look.paper(_book, place.call(8, 6, 374, tall - 12), k, -1)
	Look.paper(_book, place.call(382, 6, 374, tall - 12), k, 1)
	if _grain == null: _grain = _make_grain()
	_book.draw_texture_rect(_grain, place.call(10, 8, 744, tall - 16), true, Color(0.45, 0.38, 0.22, 0.045))
	# The fold down the middle.
	var fold: Rect2 = place.call(366, 6, 32, tall - 12)
	var shade := Color(0.31, 0.235, 0.098, 0.22)
	var clear := Color(shade, 0.0)
	var mid := fold.position.x + fold.size.x * 0.5
	for half: Array in [[fold.position.x, mid, clear, shade], [mid, fold.end.x, shade, clear]]:
		_book.draw_polygon(PackedVector2Array([Vector2(half[0], fold.position.y), Vector2(half[1], fold.position.y), Vector2(half[1], fold.end.y), Vector2(half[0], fold.end.y)]), PackedColorArray([half[2], half[3], half[3], half[2]]))
	var grid := _grid()
	var side: float = grid.side
	for index in range(_levels.size()):
		if _names[index].get_meta(&"stamp") != StampBook.EMPTY: continue
		var middle: Vector2 = at + (_cell(index, grid) + Vector2(Vector2(grid.cell).x * 0.5, side * 0.5)) * k
		var radius := side * 0.39 * k
		_book.draw_circle(middle + Vector2(0, k), radius + k * 0.5, DIMPLE_LIP, true, -1.0, true)
		_book.draw_circle(middle, radius, DIMPLE, true, -1.0, true)
		_book.draw_circle(middle, radius, DIMPLE_EDGE, false, 2.0 * k, true)

static func _make_grain() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.35
	return ImageTexture.create_from_image(noise.get_seamless_image(128, 128))

## A few faint specks on the backdrop, the same every time.
func _stars() -> void:
	var sky := get_child(0) as ColorRect
	for index in range(46):
		var spot := Vector2(fmod(index * 271.0 + 83.0, maxf(1.0, sky.size.x)), fmod(index * 181.0 + 47.0, maxf(1.0, sky.size.y)))
		sky.draw_circle(spot, 2.0 + index % 2, Color(0.81, 0.89, 0.72, 0.25 + 0.1 * (index % 4)))
