extends Control
## A small round window that springs open over a talk and shows what happens somewhere else, never over who stands here nor
## the bell it belongs to. A story file names it ({"kind": "window", "look", "variant"}, content/story/layer.gd) and level_talk.gd opens it.
##
## A look is two files in assets/talk/window: <look>.webp, its square drawings in a row, made beforehand (so it costs the level
## no triangles), and <look>.json: {"holds": seconds each drawing is held, "loop": it goes round again (else the last one stays), "rang":
## the drawing on which the bell's sound arrives (rings travel from the bell until then), "shuts": it is gone after its last drawing, and
## what is said comes after it, "shoved": pushed wide a moment after it
## opened, "scenes": the drawings a new scene starts with, 0 first, when it shows more than one, "pips": {slot: [x, y]}: the players' own two pips stand there (parts of the frame, at their feet)}. A variant is
## <look>_<variant>.webp with the look's own .json, or its own; one that is not drawn yet is the plain look.
##
## The talk goes on once all of it was seen (`played`), and it stays up until close(): each scene of it for FULL at least,
## and its last drawing for LAST (held()). Reduce motion shows the last drawing, still.
## In a call (layer.gd "calls") it springs out of the whistle and goes back into it (`out_of`), and turn() changes what it shows.
const SafeArea = preload("res://presentation/safe_area.gd")
const Snapshots = preload("res://presentation/kit/pip_snapshots.gd")
const Look = preload("res://presentation/spirit_look.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const FOLDER := "res://assets/talk/window/"
## How tall a pip stands in a drawing with "pips", and how its picture is taken.
const PIP_TALL := 0.24
const PIP_SIZE := Vector2i(256, 256)
const PIP_FOV := 28.0
const PIP_YAW := -0.45
## The window's side as a part of the safe area's height, the first with room for it, and the air between it and the bell or
## the screen's edge. It is looked for this far apart.
const SIDES := [0.72, 0.66, 0.6, 0.54, 0.48, 0.42]
## How tall a one it can be over the panel, for which the talk's camera makes room as it does for the biggest without.
const OVER_WORDS := 0.54
const GAP := 0.05
## The one side of a small one.
const SMALL := 0.42
## Thumb size, over the thing it springs out of.
const TINY := 0.2
const LOOK := 0.08
## What of a story file's row makes it another window; the rest says when it comes.
const DRAWN := ["look", "variant", "tiny", "out_of"]
const POP := 0.32
const FULL := 3.5
const LAST := 1.2
## When a shoved one is pushed wide, and how long that takes.
const SHOVE := 0.75
const SHOVE_TIME := 0.18
const SHUT := 0.16
## The sound on its way: rings from the bell to the window, one setting off every WAVE_EVERY seconds, and over nobody's face.
const WAVE_EVERY := 0.28
const WAVE_TIME := 0.7
## With less way than this between the bell and the window (parts of its size) its rings would be behind it: none.
const WAVE_ROOM := 0.25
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
## () -> where on screen it springs from and shuts to (INF: right where it is), in this control's coordinates.
var out_of: Callable
var small := false
var tiny := false

var _look := {}
var _rows: Dictionary = {}
var _sheet: Texture2D
var _bell := Rect2()
var _window := Rect2()
## How far from the middle of the bell its rings set off (leaves()).
var _start := 0.0
## Since it opened, and since what it shows was put in it.
var _open := 0.0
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
	turn(look)

## Shows `look` from its first drawing, in the same window.
func turn(look: Dictionary) -> void:
	_look = look
	_rows = held(rows(look))
	_sheet = LazyScripts.fetch(sheet(look))
	_time = 0.0
	_seen = false

## Whether anybody drew this.
func drawn(look: Dictionary) -> bool:
	return not sheet(look).is_empty()

func shows(look: Dictionary) -> bool:
	return DRAWN.all(func(key: String) -> bool: return _look.get(key) == look.get(key))

## Where it is on screen, no area before it is open or once it shuts.
func place() -> Rect2:
	return _window if visible and _shut < 0.0 else Rect2()

## Seconds until its last drawing is up, whole: what somebody who saw it would say something about. 0 for one that goes round.
static func arrives(look_rows: Dictionary, still: bool) -> float:
	# One that shuts is over what is said until it has gone, still or not.
	if look_rows.get("shuts", false): return length(look_rows) + (0.0 if still else SHUT)
	if still: return 0.0
	return POP if look_rows.get("loop", false) else maxf(length(look_rows) - float(look_rows.holds[-1]), 0.0) + POP

## Seconds until one that "shuts" is gone; 0 for one that stays.
func shuts_in() -> float:
	return maxf(arrives(_rows, reduced) - _time, 0.0) if _rows.get("shuts", false) and _shut < 0.0 else 0.0

## The view is another one at once: it looks for its place in that.
func place_again() -> void:
	if _shut < 0.0: visible = false

## Shut again; it frees itself.
func close() -> void:
	if _shut >= 0.0: return
	_shut = 0.0
	if reduced or not visible: queue_free()

## Gone now if it was shutting (talk_view.gd cut()).
func end_shut() -> void:
	if _shut < 0.0: return
	visible = false
	queue_free()

## The part of the screen's height it wants for itself, air and all.
static func room(words: bool, little := false) -> float:
	return (SMALL if little else OVER_WORDS if words else float(SIDES[0])) + GAP * 2.0

## `look_rows` with the last drawing of each scene held long enough for a look at all of it.
static func held(look_rows: Dictionary) -> Dictionary:
	if look_rows.get("loop", false) or look_rows.get("shuts", false): return look_rows
	var holds: Array = look_rows.holds.duplicate()
	holds[-1] = maxf(holds[-1], LAST)
	var starts: Array = look_rows.get("scenes", [0])
	for index in starts.size():
		var last: int = (holds.size() if index == starts.size() - 1 else int(starts[index + 1])) - 1
		var takes := length({"holds": holds.slice(int(starts[index]), last + 1)})
		holds[last] += maxf(0.0, FULL + (_grown_at(look_rows) if index == 0 else 0.0) - takes)
	return look_rows.merged({"holds": holds}, true)

## When it has its full size.
static func _grown_at(look_rows: Dictionary) -> float:
	return SHOVE + SHOVE_TIME if look_rows.get("shoved", false) else POP

## Where a window sits in `safe`: over nobody of `taken` nor the bell, as big as it goes there and as near the middle; where
## there is no such place, wherever it covers least.
static func spot(bell: Rect2, safe: Rect2, taken: Array, sides: Array = SIDES) -> Rect2:
	var inner := safe.grow(-safe.size.y * GAP)
	var keeps_off: Array = taken + ([bell] if bell.has_area() else [])
	var best := Rect2()
	for share: float in sides:
		var side := safe.size.y * share
		var room := inner.size - Vector2(side, side)
		var steps := Vector2i((room / (safe.size.y * LOOK)).ceil()).maxi(1)
		var least := [INF, INF]
		for index in (steps.x + 1) * (steps.y + 1):
			var here := Rect2(inner.position + room * Vector2(index % (steps.x + 1), index / (steps.x + 1)) / Vector2(steps), Vector2(side, side))
			var found := [0.0, here.get_center().distance_squared_to(safe.get_center())]
			for rect: Rect2 in keeps_off: found[0] += here.intersection(rect).get_area()
			if found[0] < least[0] - 1.0 or (found[0] < least[0] + 1.0 and found[1] < least[1]):
				least = found
				best = here
		if least[0] < 1.0: break
	return best

## How far from `from` the way to `to` is past everybody of `taken` who stands on it, looked at every hundredth.
static func leaves(from: Vector2, to: Vector2, taken: Array) -> float:
	for step in range(100, 0, -1):
		var at := from.lerp(to, step / 100.0)
		if taken.any(func(rect: Rect2) -> bool: return rect.has_point(at)): return from.distance_to(at)
	return 0.0

func _process(delta: float) -> void:
	if not visible:
		if there.is_valid() and not there.call(): return
		visible = true
		var found: Array = around.call() if around.is_valid() else [Rect2(), []]
		_bell = found[0]
		var safe := SafeArea.rect(get_viewport())
		_window = spot(_bell, safe, found[1], [TINY] if tiny else [SMALL] if small else SIDES)
		var source: Vector2 = out_of.call() if tiny and out_of.is_valid() else Vector2.INF
		if source != Vector2.INF: _window.position = (source - Vector2(_window.size.x * 0.5, _window.size.y * 1.3)).clamp(safe.position, safe.end - _window.size)
		_start = leaves(_bell.get_center(), _window.get_center(), found[1])
	_time += delta
	_open += delta
	if _shut >= 0.0:
		_shut += delta
		if _shut >= SHUT: queue_free()
	_index = drawing(_rows, _time, reduced)
	if _rows.get("shuts", false) and _time >= length(_rows): close()
	if not _seen and _time >= length(_rows) and _open >= _grown_at(_rows) + FULL:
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
	var grown := _spring(clampf(_open / POP, 0.0, 1.0))
	if _rows.get("shoved", false): grown *= 0.72 + 0.28 * _spring(clampf((_time - SHOVE) / SHOVE_TIME, 0.0, 1.0))
	return grown * (1.0 - clampf(_shut / SHUT, 0.0, 1.0))

func _draw() -> void:
	if _sheet == null: return
	var grown := _grown()
	var middle := _window.get_center()
	var from: Vector2 = out_of.call() if out_of.is_valid() and not reduced and grown < 1.0 else Vector2.INF
	if from != Vector2.INF: middle = from.lerp(middle, clampf(grown, 0.0, 1.0))
	var shown := Rect2(middle - _window.size * 0.5 * grown, _window.size * grown)
	if not reduced and _bell.has_area() and _index < int(_rows.get("rang", 0)): _draw_wave(shown)
	var frame := float(_sheet.get_height())
	draw_texture_rect_region(_sheet, shown, Rect2(_index * frame, 0, frame, frame))
	for slot: String in _rows.get("pips", {}): _draw_pip(slot, shown, Vector2(_rows.pips[slot][0], _rows.pips[slot][1]))

func _draw_wave(shown: Rect2) -> void:
	var from := _bell.get_center()
	var way := shown.get_center() - from
	var far := maxf(way.length() - shown.size.x * 0.5, 1.0)
	var unit := _window.size.x
	if far - _start < unit * WAVE_ROOM: return
	way = way.normalized()
	for ring in 3:
		if _time < ring * WAVE_EVERY: continue
		var t := fmod(_time - ring * WAVE_EVERY, WAVE_TIME) / WAVE_TIME
		var radius := unit * (0.07 + 0.09 * t)
		var middle := from + way * (lerpf(_start, far, t) - radius * 0.6)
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
	var made := Snapshots.request(Look.PEACH if slot == "p0" else Look.MINT, pip.outfit(), PIP_SIZE, PIP_YAW, _drawn.bind(slot), Look.JOY, PIP_FOV)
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
