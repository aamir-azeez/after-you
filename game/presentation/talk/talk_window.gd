extends Control
## A small round window that springs open over a talk and shows what happens somewhere else, never over who stands here nor
## the bell it belongs to. A story file names it ({"kind": "window", "look", "variant"}, content/story/layer.gd) and level_talk.gd opens it.
##
## A look is two files in assets/talk/window: <look>.webp, its square drawings in a row, made beforehand (so it costs the level
## no triangles), and <look>.json: {"holds": seconds each drawing is held, "loop": it goes round again (else the last one stays), "rang":
## the drawing on which the bell's sound arrives (rings travel from the bell until then), "shoved": pushed wide a moment after it
## opened, "pips": {slot: [x, y]}: the players' own two pips stand there (parts of the frame, at their feet)}. A variant is
## <look>_<variant>.webp with the look's own .json, or its own; one that is not drawn yet is the plain look.
##
## The talk goes on once all of it was seen (`played`), and it stays up until close(). Reduce motion shows the last drawing, still.
const SafeArea = preload("res://presentation/safe_area.gd")
const Snapshots = preload("res://presentation/kit/pip_snapshots.gd")
const Look = preload("res://presentation/spirit_look.gd")
const PipOutfit = preload("res://presentation/pip_outfit.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const FOLDER := "res://assets/talk/window/"
## How tall a pip stands in a drawing with "pips", and how its picture is taken.
const PIP_TALL := 0.24
const PIP_SIZE := Vector2i(256, 256)
const PIP_FOV := 28.0
const PIP_YAW := -0.45
## The window's side as a part of the safe area's height, and the air between it and the bell or the screen's edge.
const SIDE := 0.42
const GAP := 0.05
const POP := 0.32
const SHUT := 0.16
## The sound on its way: rings from the bell to the window, one setting off every WAVE_EVERY seconds.
const WAVE_EVERY := 0.28
const WAVE_TIME := 0.7
const WHITE := Color("ffffff")
const EDGE := Color("2b3a33")

## All of it was seen once.
signal played

var reduced := false
## Slot -> its pip (presentation/spirit_visual.gd), for its colour and what it wears.
var pips: Callable
## () -> whether the talk's camera has arrived; the window waits for it, as words do.
var there: Callable
## () -> [the bell's place on screen (no area: none in sight), what else it keeps off], in this control's coordinates.
var around: Callable

var _rows: Dictionary = {}
var _sheet: Texture2D
var _bell := Rect2()
var _window := Rect2()
var _time := 0.0
var _index := 0
var _seen := false
var _shut := -1.0
var _faces := {}

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

## The drawings of a picture row, "" when nobody has drawn them.
static func sheet(look: Dictionary) -> String:
	var plain := FOLDER + str(look.get("look", ""))
	var own := "%s_%d.webp" % [plain, int(look.get("variant", 0))]
	if look.has("variant") and ResourceLoader.exists(own): return own
	return plain + ".webp" if ResourceLoader.exists(plain + ".webp") else ""

static func rows(look: Dictionary) -> Dictionary:
	var own := sheet(look).get_basename() + ".json"
	return JSON.parse_string(FileAccess.get_file_as_string(own if FileAccess.file_exists(own) else FOLDER + str(look.look) + ".json"))

func open(look: Dictionary) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rows = rows(look)
	_sheet = LazyScripts.fetch(sheet(look))

## Shut again; it frees itself.
func close() -> void:
	if _shut >= 0.0: return
	_shut = 0.0
	if reduced or not visible: queue_free()

## Where a window sits in `safe`: beside the bell, on the side with more room, or high in a corner, whichever covers least of `taken`.
static func spot(bell: Rect2, safe: Rect2, taken: Array) -> Rect2:
	var side := safe.size.y * SIDE
	var gap := safe.size.y * GAP
	var size := Vector2(side, side)
	var inner := safe.grow(-gap)
	var places: Array[Vector2] = []
	if bell.has_area():
		var level := bell.get_center().y - side * 0.5
		var left := Vector2(bell.position.x - gap - side, level)
		var right := Vector2(bell.end.x + gap, level)
		places.append_array([left, right] if bell.get_center().x > safe.get_center().x else [right, left])
	places.append_array([inner.position, Vector2(inner.end.x - side, inner.position.y), Vector2(inner.get_center().x - side * 0.5, inner.position.y)])
	var best := Rect2()
	var least := INF
	for place: Vector2 in places:
		var here := Rect2(place.clamp(inner.position, inner.end - size), size)
		var covered: float = (taken + [bell]).reduce(func(sum: float, rect: Rect2) -> float: return sum + here.intersection(rect).get_area(), 0.0)
		if covered < least - 1.0:
			best = here
			least = covered
	return best

func _process(delta: float) -> void:
	if not visible:
		if there.is_valid() and not there.call(): return
		visible = true
		var found: Array = around.call() if around.is_valid() else [Rect2(), []]
		_bell = found[0]
		_window = spot(_bell, SafeArea.rect(get_viewport()), found[1])
	_time += delta
	if _shut >= 0.0:
		_shut += delta
		if _shut >= SHUT: queue_free()
	_index = drawing(_rows, _time, reduced)
	if not _seen and _time >= length(_rows):
		_seen = true
		played.emit()
	queue_redraw()

static func length(look_rows: Dictionary) -> float:
	return look_rows.holds.reduce(func(sum: float, hold: float) -> float: return sum + hold, 0.0)

## Which drawing is up `time` seconds after it opened.
static func drawing(look_rows: Dictionary, time: float, still: bool) -> int:
	var holds: Array = look_rows.holds
	if still: return holds.size() - 1
	var at := fmod(time, length(look_rows)) if look_rows.get("loop", false) else time
	for index in holds.size():
		if at < float(holds[index]): return index
		at -= float(holds[index])
	return holds.size() - 1

## A spring that goes a little past 1 and settles there.
static func _spring(t: float) -> float:
	return 1.0 + 2.7 * pow(t - 1.0, 3) + 1.7 * pow(t - 1.0, 2)

## The window's size now: it springs open, a shoved one is pushed wider a moment later, and it draws in to shut.
func _grown() -> float:
	if reduced: return 1.0
	var grown := _spring(clampf(_time / POP, 0.0, 1.0))
	if _rows.get("shoved", false): grown *= 0.72 + 0.28 * _spring(clampf((_time - 0.75) / 0.18, 0.0, 1.0))
	return grown * (1.0 - clampf(_shut / SHUT, 0.0, 1.0))

func _draw() -> void:
	if _sheet == null: return
	var grown := _grown()
	var shown := Rect2(_window.get_center() - _window.size * 0.5 * grown, _window.size * grown)
	if not reduced and _bell.has_area() and _index < int(_rows.get("rang", 0)): _draw_wave(shown)
	var frame := float(_sheet.get_height())
	draw_texture_rect_region(_sheet, shown, Rect2(_index * frame, 0, frame, frame))
	for slot: String in _rows.get("pips", {}): _draw_pip(slot, shown, Vector2(_rows.pips[slot][0], _rows.pips[slot][1]))

func _draw_wave(shown: Rect2) -> void:
	var from := _bell.get_center()
	var way := shown.get_center() - from
	var far := maxf(way.length() - shown.size.x * 0.5, 1.0)
	way = way.normalized()
	var unit := _window.size.x
	for ring in 3:
		if _time < ring * WAVE_EVERY: continue
		var t := fmod(_time - ring * WAVE_EVERY, WAVE_TIME) / WAVE_TIME
		var radius := unit * (0.07 + 0.09 * t)
		var middle := from + way * (far * t - radius * 0.6)
		var angle := way.angle()
		draw_arc(middle, radius, angle - 0.85, angle + 0.85, 20, EDGE, unit * 0.04, true)
		draw_arc(middle, radius, angle - 0.82, angle + 0.82, 20, WHITE, unit * 0.022, true)

func _draw_pip(slot: String, shown: Rect2, feet: Vector2) -> void:
	var picture := _pip(slot)
	if picture.is_empty(): return
	var side := shown.size.y * PIP_TALL * 1.3
	var box := Rect2(shown.position + feet * shown.size - Vector2(side * 0.5, side * 0.86), Vector2(side, side))
	# The sticker's white edge: its own shape in white, pushed out all round.
	var edge := shown.size.x * 0.012
	for step in 12: draw_texture_rect(picture[1], Rect2(box.position + Vector2.from_angle(step * TAU / 12.0) * edge, box.size), false)
	draw_texture_rect(picture[0], box, false)

## [the pip's picture, its white silhouette], empty until it has been drawn; asked for once a slot.
func _pip(slot: String) -> Array:
	if _faces.has(slot): return _faces[slot]
	var pip: Node3D = pips.call(slot) if pips.is_valid() else null
	if pip == null: return []
	_faces[slot] = []
	var made := Snapshots.request(Look.PEACH if slot == "p0" else Look.MINT, pip.outfit(), PIP_SIZE, PIP_YAW, _drawn.bind(slot), PipOutfit.STUDIO, Look.JOY, PIP_FOV)
	if made != null: _drawn("", made, slot)
	return _faces[slot]

func _drawn(_key: String, texture: Texture2D, slot: String) -> void:
	var white := texture.get_image()
	if white == null or white.is_empty(): return
	white = white.duplicate()
	white.convert(Image.FORMAT_RGBA8)
	var bytes := white.get_data()
	for at in range(0, bytes.size(), 4):
		bytes[at] = 255
		bytes[at + 1] = 255
		bytes[at + 2] = 255
	white.set_data(white.get_width(), white.get_height(), false, Image.FORMAT_RGBA8, bytes)
	_faces[slot] = [texture, ImageTexture.create_from_image(white)]
