extends "res://presentation/kit/pieces/piece.gd"
## World kit: a swing span, a platform with a "pivot_cm" (core/physical/pieces_rules.gd), in
## one of its styles (content/dressing/prop_styles.gd "span"; piece_styles.gd picks which, by
## the platform's id; built by kit/new_pieces.gd, models/swing_span.py).
##
##   "plank": a plank walkway on a round turntable, turning on a stout timber drum with a
##       capstan head on top. The drum stands on the ground at the pivot, as wide as the
##       solid the pivot's tiller is (core/solid_footprint.gd HAND); the walkway lies exactly
##       over each stop's rect at rest and nowhere else, laid in model lengths at the model's
##       own plank pitch, and the turntable fills the ground from the drum to its heel. A
##       span with no tiller (it rests where it lies) has no capstan head. The capstan's bars and
##       knobs stay inside the drum's radius, so they never sweep the ring where a pip stands
##       to work it, and turn with the span: the tiller is fixed on the span, the one thing
##       a pip works, with no lever, rope or pipe of its own.
##
## `root` stands at the pivot at the walking height and turns about up: the span's one pose,
## so a pip or an item riding it is turned about the pivot with it (shift, new_pieces.gd ride).
## It turns at SWING_DEGREES_A_SECOND the way PiecesRules.swing_way says, and rests exactly on
## the stop's pose, no overshoot. Presentation only: the snapshot's stop alone decides.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const STYLES := ["plank"]
const Models = preload("res://presentation/kit/models.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const MODEL := "res://assets/models/swing_span.glb"
## Radians a second the span turns, the simulation's own pace for it.
const RATE := deg_to_rad(float(PiecesRules.SWING_DEGREES_A_SECOND))
## The model's walkway: its length and width (m, models/swing_span.py).
const MODEL_LENGTH := 1.0
const MODEL_WIDTH := 0.96
## How high a tiller's bubble tail lands over the pivot (m): over the capstan's knobs.
const TILLER_TOP := 0.62

var _pivot_cm: Array = []
var _rects: Array = []
var _floors: Array = []
## Quarter turns of each stop from the first, the way +x turns toward +z.
var _quarters: Array[int] = []
## The span's turn now and where it is going (root.rotation.y, radians, continuous), and the stop.
var _angle := 0.0
var _target := 0.0
var _at := 0

## A span in `span_style` for `spec`: {"pivot_cm": [x, z], "height": walking height m,
## "stops": [rect_cm per stop, the first its rest], "floors": [rect_cm of every floor], "knob":
## the capstan's colour, "tiller": whether a tiller works it (default true)}, in `parent` (the terrain).
static func build(span_style: String, spec: Dictionary, parent: Node3D) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/swing_span.gd").new()
	piece._make(span_style if span_style in STYLES else "plank", spec, parent)
	return piece

## The walkway's way out from the post, its length from the post's axis to the far end, how
## far from the axis the stop's rect starts and its width (m), for the first stop `rect_cm`
## and the pivot: {"dir": Vector2 (x, z), "length", "start", "width"}.
static func run_of(pivot_cm: Array, rect_cm: Array) -> Dictionary:
	var rect := Rect2(float(rect_cm[0]) / 100.0, float(rect_cm[1]) / 100.0, float(int(rect_cm[2]) - int(rect_cm[0])) / 100.0, float(int(rect_cm[3]) - int(rect_cm[1])) / 100.0)
	var pivot := Vector2(float(pivot_cm[0]), float(pivot_cm[1])) / 100.0
	var away := rect.get_center() - pivot
	if absf(away.x) >= absf(away.y):
		var east := away.x >= 0.0
		return {"dir": Vector2(1.0 if east else -1.0, 0.0), "length": absf((rect.end.x if east else rect.position.x) - pivot.x), "start": absf((rect.position.x if east else rect.end.x) - pivot.x), "width": rect.size.y}
	var south := away.y >= 0.0
	return {"dir": Vector2(0.0, 1.0 if south else -1.0), "length": absf((rect.end.y if south else rect.position.y) - pivot.y), "start": absf((rect.position.y if south else rect.end.y) - pivot.y), "width": rect.size.x}

## Where point `at` (parent space) that sits at its stop's pose is drawn now: turned about
## the pivot by what the span still has to turn. The offset from `at` (a rider's draw offset).
func shift(at: Vector3) -> Vector3:
	var pivot := root.position
	var around := Vector3(at.x - pivot.x, 0.0, at.z - pivot.z)
	return Basis(Vector3.UP, _angle - _target) * around - around

## Shows the span at stop `index`: turned there, or at once.
func set_value(index: int, immediate: bool = false) -> void:
	if index < 0 or index >= _quarters.size(): return
	var goal := -float(_quarters[index]) * PI / 2.0
	if index != _at:
		var turn := wrapf(goal - _angle, -PI, PI)
		# A half turn goes the way round that stands clear of every floor.
		if absf(absf(turn) - PI) < 0.01:
			turn = -signf(float(PiecesRules.swing_way(_pivot_cm, _rects[_at], _rects[index], _floors))) * PI
		_target = _angle + turn
		_at = index
	if immediate:
		_target = goal
		_angle = goal
		root.rotation.y = _angle

func moving() -> bool:
	return not is_equal_approx(_angle, _target)

func advance(delta: float) -> void:
	_angle = move_toward(_angle, _target, maxf(delta, 0.0) * RATE)
	root.rotation.y = _angle

func moving_parts() -> Array[Node3D]:
	return [root]

func _make(span_style: String, spec: Dictionary, parent: Node3D) -> void:
	style = span_style
	_pivot_cm = spec.pivot_cm
	_rects = spec.stops
	_floors = spec.get("floors", [])
	for rect: Array in _rects: _quarters.append(maxi(PiecesRules.quarters(_pivot_cm, _rects[0], rect), 0))
	var at := Vector3(float(_pivot_cm[0]) / 100.0, float(spec.get("height", 0.0)), float(_pivot_cm[1]) / 100.0)
	var colors := {"timber": Parts.TIMBER, "timber_dark": Parts.TIMBER_DARK, "timber_light": Parts.TIMBER_LIGHT, "iron": Parts.IRON, "knob": spec.get("knob", Parts.CREAM)}
	# The drum stands still on the ground; the rest turns with the span.
	var post := Models.still(MODEL, "swing_post", colors, parent, false)
	post.position = at
	_root("SwingSpan_" + style, at, parent, false)
	anchor = root
	var run := run_of(_pivot_cm, _rects[0])
	var aim := Node3D.new()
	aim.name = "SpanAim"
	aim.rotation.y = atan2(-float((run.dir as Vector2).y), float((run.dir as Vector2).x))
	root.add_child(aim)
	var width := float(run.width)
	# The walkway over the stop's rect only, in whole model lengths (the board's own pitch).
	var start := float(run.start)
	var reach := float(run.length) - start
	var count := maxi(1, roundi(reach / MODEL_LENGTH))
	for index in range(count):
		var planks := Models.moving(MODEL, "span_planks", colors, aim)
		planks.name = "span_planks_%d" % index
		planks.position.x = start + reach * float(index) / float(count)
		planks.scale = Vector3(reach / float(count) / MODEL_LENGTH, 1.0, width / MODEL_WIDTH)
	var plate := Models.moving(MODEL, "span_plate", colors, aim)
	var across := maxf(width, 2.0 * start) / MODEL_WIDTH
	plate.scale = Vector3(across, 1.0, across)
	if bool(spec.get("tiller", true)): Models.moving(MODEL, "span_head", colors, aim)
	ContactShadows.raised(post)
	ContactShadows.raised(aim)
