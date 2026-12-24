extends "res://presentation/kit/pieces/piece.gd"
## World kit: a cabin on a big wheel's rim (a platform's "rim", core/physical/pieces_rules.gd), in one of its styles
## (content/dressing/prop_styles.gd "rim"). Its `root` is the cabin's deck, hung exactly where the snapshot's ride has it and
## drawn on between two ticks. The first cabin of a wheel also stands the wheel itself: its hoop, which turns with it, the legs
## behind it, a rope from its hub to every "crank" pad that winds it, and a belt to a wheel beside it on the same crank.
##
##   "plain": boxes and tubes.
##   a level set's own (content/space/sets.gd), from its model: ROW.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Models = preload("res://presentation/kit/models.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const Sets = preload("res://content/space/sets.gd")
const STYLES := ["plain"]
## What a set's "rim" gives: its model's parts "cabin" (the deck at its origin, 1.6 m square) and "hoop" (facing the camera,
## "radius" m to the pins), "paints" (what the cabins' "tint" slot takes in turn) and the slots its "legs", "ties", "feet" and
## "base" are coloured by.
const ROW := {"cabin": "", "hoop": "", "radius": 3.0, "tint": "", "paints": [], "legs": "", "ties": "", "feet": "", "base": ""}
const PLAIN := {"legs": Parts.IRON_LIGHT, "ties": Parts.IRON, "feet": Parts.TIMBER_DARK, "base": Parts.TIMBER}
## How far behind the decks' middle (m) the hoop and its legs stand.
const HOOP := 1.0
## How far off the hub's middle a belt runs (m).
const PULLEY := 0.2
const LEGS := 1.36
## Turns a crank's drum makes for one of the wheel's.
const GEAR := 5.0
## Seconds the wheel takes to go once round by itself when the stage is done.
const ONCE := 2.3

var _rim: Dictionary
var _stops: Array = []
var _anchors: Array[Vector3] = []
var _centre := Vector3.ZERO
var _radius := 0.0
var _index := 0
var _ride: Dictionary = {}
var _clock := 0.0
var _hoop: Node3D
var _cranks: Array = []
var _angle := 0.0
var _turned := 0.0
var _once := -1.0

## The cabin of `platform` over `stops` (its crossings, in order), painted in the `paint`th colour. `options`: "wheel" (this
## cabin stands the wheel too), "cranks" (the pads that wind it) and "belts" [[x, z of another wheel's middle, cm, 1 or -1]]
## (the wheels a belt joins it to, crossed when they turn opposite ways).
static func build(rim_style: String, platform: Dictionary, stops: Array, paint: int, parent: Node3D, options: Dictionary = {}) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/rim_wheel.gd").new()
	piece._make(rim_style if Sets.fits("rim", rim_style) else STYLES[0], platform, stops, paint, parent, options)
	return piece

func _make(rim_style: String, platform: Dictionary, stops: Array, paint: int, parent: Node3D, options: Dictionary) -> void:
	style = rim_style
	_rim = platform.rim
	_stops = stops
	for stop: Dictionary in stops: _anchors.append(Vector3(float(stop.rect_cm[0] + stop.rect_cm[2]) * 0.5, float(stop.height_cm), float(stop.rect_cm[1] + stop.rect_cm[3]) * 0.5) / 100.0)
	_centre = Vector3(float(_rim.centre_cm[0]) / 100.0, float(_rim.centre_cm[1]) / 100.0, _anchors[0].z)
	_radius = float(PiecesRules.rim_radius(_rim, stops[0])) / 100.0
	_root("RimCabin", _anchors[0], parent, false)
	anchor = root
	var size := Vector2(float(stops[0].rect_cm[2] - stops[0].rect_cm[0]), float(stops[0].rect_cm[3] - stops[0].rect_cm[1])) / 160.0
	var row: Dictionary = Sets.row(rim_style).get("rim", {})
	if row.is_empty(): Parts.box(Vector3(size.x * 1.6, 0.08, size.y * 1.6), Parts.TIMBER_LIGHT, Vector3(0, -0.04, 0), root)
	else:
		var own: Script = Sets.of(rim_style)
		var cabin := Models.moving(own.MODEL, str(row.cabin), own.COLORS.merged({str(row.tint): own.COLORS[row.paints[paint % row.paints.size()]]}, true), root)
		cabin.scale = Vector3(size.x, 1.0, size.y)
	if options.get("wheel", false): _wheel(parent, options.get("cranks", []), options.get("belts", []))
	_place(_rest())

func _wheel(parent: Node3D, cranks: Array, belts: Array) -> void:
	var row: Dictionary = Sets.row(style).get("rim", {})
	var own: Script = Sets.of(style)
	var color := func(part: String) -> Color: return PLAIN[part] if row.is_empty() else own.COLORS[row[part]]
	if row.is_empty():
		_hoop = Node3D.new()
		parent.add_child(_hoop)
		Parts.torus(_radius, 0.05, PLAIN.legs, Vector3.ZERO, _hoop, 40, 6).rotation.x = PI * 0.5
		for turn: float in [0.0, PI * 0.5]:
			Parts.box(Vector3(_radius * 2.0, 0.09, 0.09), PLAIN.ties, Vector3.ZERO, _hoop).rotation.z = turn
	else:
		_hoop = Models.moving(own.MODEL, str(row.hoop), own.COLORS, parent)
		_hoop.scale = Vector3.ONE * _radius / float(row.radius)
	_hoop.name = "RimHoop"
	_hoop.position = _centre + Vector3(0, 0, -HOOP)
	var tube := Parts.Primitives.shared_material(color.call("legs"))
	var dark := Parts.Primitives.shared_material(color.call("ties"))
	var hub := _centre + Vector3(0, 0, -LEGS)
	var foot := _radius + 1.15
	for side: float in [-1.0, 1.0]:
		Parts.Primitives.bar_between(hub, hub + Vector3(side * 1.9, -foot, 0), 0.12, tube, parent)
		Parts.Primitives.bar_between(hub + Vector3(side * 0.95, -foot * 0.5, 0), hub + Vector3(0, -foot, 0), 0.06, dark, parent)
		Parts.box(Vector3(0.7, 0.14, 0.9), color.call("feet"), hub + Vector3(side * 1.9, -foot, 0), parent)
	Parts.Primitives.bar_between(hub + Vector3(-0.95, -foot * 0.5, 0), hub + Vector3(0.95, -foot * 0.5, 0), 0.07, dark, parent)
	Parts.box(Vector3(4.7, 0.1, 0.5), color.call("base"), hub + Vector3(0, -foot - 0.1, 0), parent)
	_cranks = cranks
	for crank: RefCounted in cranks:
		crank.drive()
		crank.tie_rope(_centre + Vector3(0, 0, -HOOP - 0.24), parent, 0.04)
	var rope := Parts.Primitives.shared_material(Parts.ROPE_TAN)
	for belt: Array in belts:
		var from := _centre + Vector3(0, 0, -HOOP - 0.24)
		var to := Vector3(float(belt[0]) / 100.0, float(belt[1]) / 100.0, from.z)
		for side: float in [-PULLEY, PULLEY]: Parts.Primitives.bar_between(from + Vector3(0, side, 0), to + Vector3(0, side * float(belt[2]), 0), 0.04, rope, parent)

## The snapshot: the cabin stands at stop `index`, or is on its `ride` there ({} at rest).
func set_ride(index: int, ride: Dictionary, immediate: bool) -> void:
	_index = index
	_ride = ride
	_clock = float(ride.get("done", 0)) if immediate or absf(_clock - float(ride.get("done", 0))) > 2.0 else maxf(_clock, float(ride.get("done", 0)) - 1.0)
	if immediate: _once = -1.0
	_place(_now())

## Once round by itself: the stage is done.
func celebrate() -> void:
	if not reduced_motion: _once = 0.0

func moving() -> bool:
	return not _ride.is_empty() or _once >= 0.0

func advance(delta: float) -> void:
	if not _ride.is_empty(): _clock = minf(_clock + delta * PiecesRules.TICKS_A_SECOND, float(_ride.done) + 1.0)
	var more := 0.0
	if _once >= 0.0:
		_once += delta / ONCE
		if _once >= 1.0: _once = -1.0
		else: more = smoothstep(0.0, 1.0, _once) * 360.0
	_place(_now() + more)

func moving_parts() -> Array[Node3D]:
	return [root, _hoop] if _hoop != null else [root]

func _rest() -> float:
	return PiecesRules.rim_angle(_rim, _stops[_index]) / 100.0

## The angle (degrees) the cabin hangs at now.
func _now() -> float:
	if _ride.is_empty() or _clock >= float(_ride.ticks): return _rest()
	var whole := int(floorf(_clock))
	var gone := lerpf(PiecesRules.rim_done(int(_ride.sweep), whole, int(_ride.ticks), bool(_ride.rolling)), PiecesRules.rim_done(int(_ride.sweep), whole + 1, int(_ride.ticks), bool(_ride.rolling)), _clock - whole)
	return (float(_ride.angle) + gone) / 100.0

func _place(degrees: float) -> void:
	var way := deg_to_rad(degrees)
	root.position = _anchors[_index] if _once < 0.0 and degrees == _rest() else _centre + Vector3(cos(way), sin(way), 0) * _radius
	if _hoop == null: return
	_hoop.rotation.z = way
	_turned += wrapf(degrees - _angle, -180.0, 180.0)
	_angle = degrees
	for crank: RefCounted in _cranks: crank.spin(deg_to_rad(_turned) * GEAR)
