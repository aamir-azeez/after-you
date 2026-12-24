extends Control
## The lunch window: a small round picture that pops up beside a bell, never over it, showing what the sound did where
## Elder is. Its drawings are made beforehand from the real models (assets/talk/window/<look>.webp, a row of square
## frames; a look with a bite in it has one row per food), so it costs the level no triangles. The "wide" look has the
## players' own two pips stood at the rope (kit/pip_snapshots.gd). The talk that opens it owns the words and sounds:
## `rang` says the bell has reached Elder. It holds its last drawing until close(). Reduce motion shows the last drawing, still.
const SafeArea = preload("res://presentation/safe_area.gd")
const Snapshots = preload("res://presentation/kit/pip_snapshots.gd")
const Look = preload("res://presentation/spirit_look.gd")
const PipOutfit = preload("res://presentation/pip_outfit.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const FOLDER := "res://assets/talk/window/"
const FRAME := 384
const FOODS := ["sandwich", "apple", "pudding"]
## Look -> the seconds each drawing is held; "loop" goes round again (else the last one stays), "rang" is the drawing on
## which the sound arrives, "food" has a row for each food.
const LOOKS := {
	"lid_drop": {"holds": [0.45, 0.25, 0.9, 0.55, 0.08, 0.6, 1.0], "rang": 3},
	"lid_open_beam": {"holds": [0.5, 0.35, 0.35], "rang": 1},
	"no_wave_bite": {"holds": [0.9, 0.7, 0.8, 0.35, 0.2, 0.45, 1.0], "food": true},
	"eating_alone": {"holds": [0.5, 0.2, 0.35, 0.7, 0.7], "loop": true, "food": true},
	"crunch": {"holds": [0.7, 0.4, 0.12, 0.1, 0.1, 0.1, 0.12, 1.0]},
	"shoved_open": {"holds": [0.22, 0.22, 0.22, 0.22], "loop": true, "shoved": true},
	"wide": {"holds": [1.2, 1.0], "rang": 1},
	"crab": {"holds": [0.6, 0.5, 0.6], "loop": true},
}
## Where the "wide" drawing wants each pip's feet, as parts of the frame, and how tall a pip stands there.
const PIP_FEET := {"p1": Vector2(0.675, 0.76), "p0": Vector2(0.795, 0.775)}
const PIP_TALL := 0.24
const PIP_SIZE := Vector2i(256, 256)
const PIP_FOV := 28.0
const PIP_YAW := -0.45
## The window's side as a part of the safe area's height, and the air between it and the bell.
const SIDE := 0.42
const GAP := 0.05
const POP := 0.32
## The sound on its way: rings from the bell to the window, one setting off every WAVE_EVERY seconds.
const WAVE_EVERY := 0.28
const WAVE_TIME := 0.7
const WHITE := Color("ffffff")
const EDGE := Color("2b3a33")

signal rang

var reduced := false
## Slot -> its pip (presentation/spirit_visual.gd), for its colour and what it wears.
var pips: Callable

var _look := ""
var _food := ""
var _wave := false
var _bell := Rect2()
var _sheet: Texture2D
var _time := 0.0
var _index := -1
var _window := Rect2()
var _faces := {}

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)

static func sheet_path(look: String, food: String) -> String:
	return "%s%s%s.webp" % [FOLDER, look, "_" + food if LOOKS[look].get("food", false) else ""]

## Shows `look` beside `bell` (the bell's place on screen, in this control's parent's coordinates, filling the screen).
## `wave` draws the sound travelling from the bell until it arrives.
func open(look: String, bell: Rect2, wave: bool, food: String = FOODS[0]) -> void:
	_look = look
	_food = food
	_wave = wave and not reduced
	_bell = bell
	_sheet = LazyScripts.fetch(sheet_path(look, food))
	_time = 0.0
	_index = -1
	_faces.clear()
	visible = true
	set_process(true)
	_place()
	_step()
	queue_redraw()

func close() -> void:
	visible = false
	set_process(false)

## Where the window sits: beside the bell on the side with more room, inside the safe area.
static func spot(bell: Rect2, safe: Rect2) -> Rect2:
	var side := safe.size.y * SIDE
	var gap := safe.size.y * GAP
	var left := bell.position.x - safe.position.x - gap
	var right := safe.end.x - bell.end.x - gap
	var x := bell.position.x - gap - side if left > right else bell.end.x + gap
	var at := Vector2(x, bell.get_center().y - side * 0.5)
	at = at.clamp(safe.position, safe.end - Vector2(side, side))
	# a bell too wide or too near the middle for either side: above or below it instead
	if Rect2(at, Vector2(side, side)).intersects(bell):
		at.y = clampf(bell.position.y - gap - side if bell.get_center().y > safe.get_center().y else bell.end.y + gap, safe.position.y, safe.end.y - side)
	return Rect2(at, Vector2(side, side))

func _place() -> void:
	_window = spot(_bell, SafeArea.rect(get_viewport()))

func _process(delta: float) -> void:
	_time += delta
	_step()
	queue_redraw()

func _step() -> void:
	var holds: Array = LOOKS[_look].holds
	var at := _time
	var index := holds.size() - 1
	if reduced:
		at = 0.0
	else:
		if LOOKS[_look].get("loop", false): at = fmod(at, holds.reduce(func(sum: float, hold: float) -> float: return sum + hold, 0.0))
		for i in holds.size():
			if at < float(holds[i]):
				index = i
				break
			at -= float(holds[i])
	if index == _index: return
	var before := _index
	_index = index
	var arrives := int(LOOKS[_look].get("rang", -1))
	if arrives >= 0 and before < arrives and index >= arrives: rang.emit()

## The window's size now: it springs open, and a shoved one is pushed wider a moment later.
func _grown() -> float:
	if reduced: return 1.0
	var t := clampf(_time / POP, 0.0, 1.0)
	var grown := 1.0 + 2.7 * pow(t - 1.0, 3) + 1.7 * pow(t - 1.0, 2)
	if LOOKS[_look].get("shoved", false):
		var push := clampf((_time - 0.75) / 0.18, 0.0, 1.0)
		grown *= 0.72 + 0.28 * (1.0 + 2.7 * pow(push - 1.0, 3) + 1.7 * pow(push - 1.0, 2))
	return grown

func _draw() -> void:
	if _sheet == null: return
	var grown := _grown()
	var shown := Rect2(_window.get_center() - _window.size * 0.5 * grown, _window.size * grown)
	if _wave and _index < int(LOOKS[_look].get("rang", LOOKS[_look].holds.size())): _draw_wave(shown)
	draw_texture_rect_region(_sheet, shown, Rect2(_index * FRAME, 0, FRAME, FRAME))
	if _look == "wide": _draw_pips(shown)

func _draw_wave(shown: Rect2) -> void:
	var from := _bell.get_center()
	var way := shown.get_center() - from
	var length := maxf(way.length() - shown.size.x * 0.5, 1.0)
	way = way.normalized()
	var unit := _window.size.x
	for i in 3:
		var t := fmod(_time - i * WAVE_EVERY, WAVE_TIME) / WAVE_TIME
		if _time < i * WAVE_EVERY: continue
		var radius := unit * (0.07 + 0.09 * t)
		var middle := from + way * (length * t - radius * 0.6)
		var angle := way.angle()
		draw_arc(middle, radius, angle - 0.85, angle + 0.85, 20, EDGE, unit * 0.04, true)
		draw_arc(middle, radius, angle - 0.82, angle + 0.82, 20, WHITE, unit * 0.022, true)

func _draw_pips(shown: Rect2) -> void:
	var tall := shown.size.y * PIP_TALL
	for slot: String in PIP_FEET:
		var picture: Variant = _pip(slot)
		if picture == null: continue
		var side := tall * 1.3
		var feet: Vector2 = shown.position + (PIP_FEET[slot] as Vector2) * shown.size
		var box := Rect2(feet - Vector2(side * 0.5, side * 0.86), Vector2(side, side))
		# the sticker's white edge: its own shape in white, pushed out all round
		var edge := shown.size.x * 0.012
		for step in 12:
			draw_texture_rect(picture[1], Rect2(box.position + Vector2.from_angle(step * TAU / 12.0) * edge, box.size), false)
		draw_texture_rect(picture[0], box, false)

## [the pip's picture, its white silhouette], null until it has been drawn.
func _pip(slot: String) -> Variant:
	if _faces.has(slot): return _faces[slot]
	var pip: Node3D = pips.call(slot) if pips.is_valid() else null
	if pip == null: return null
	var colour: Color = Look.PEACH if slot == "p0" else Look.MINT
	var made := Snapshots.request(colour, pip.outfit(), PIP_SIZE, PIP_YAW, _drawn.bind(slot), PipOutfit.STUDIO, Look.JOY, PIP_FOV)
	if made != null: _drawn("", made, slot)
	return _faces.get(slot)

func _drawn(_key: String, texture: Texture2D, slot: String) -> void:
	var white := texture.get_image()
	if white == null or white.is_empty(): return
	white = white.duplicate()
	white.convert(Image.FORMAT_RGBA8)
	var bytes := white.get_data()
	for i in range(0, bytes.size(), 4):
		bytes[i] = 255
		bytes[i + 1] = 255
		bytes[i + 2] = 255
	white.set_data(white.get_width(), white.get_height(), false, Image.FORMAT_RGBA8, bytes)
	_faces[slot] = [texture, ImageTexture.create_from_image(white)]
	queue_redraw()
