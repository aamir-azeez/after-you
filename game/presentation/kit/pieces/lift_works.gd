extends RefCounted
## What works a lift whose style is a space set's kind (content/space/sets.gd "lift"), from that row's "works": parts that
## stand still round it, a vessel that tips while the lift goes up and pours on it, and a line from each control to them.
##   "still"  [parts], sharing the lift's origin: the middle of its deck at the bottom stop
##   "tips"   {"part", "at" [x, y, z] m, "degrees"}: turns forward about x while the lift rises or stands at the top
##   "pours"  {"part" (a strand 1 m long, hung from its origin), "from" [x, y, z] in the vessel's own space, "splash": part}
##   "line"   {"at" [x, y, z], "side" (m along x to the end nearer the control), "slot", "width", "hung": [parts]}: a pad's
##            line droops and carries the hung things, which swing as the vessel tips; a lever's is short and carries none
## The tilt follows the way the lift went last, so a replay, a retry and a skip show the same thing.
const Models = preload("res://presentation/kit/models.gd")
const SpaceSet = preload("res://presentation/kit/space_set.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const TIP_SECONDS := 0.4
## Water falls once the vessel is this far over (a share of its tilt).
const FLOWS := 0.55
const SWING_SECONDS := 2.4
const DROOP := 0.035
const BITS_OF_LINE := 8

var _row: Dictionary
var _bottom := 0.0
var _top := 1.0
var _height := 0.0
var _vessel: Node3D
var _strand: Node3D
var _splash: Node3D
var _hung: Array[Node3D] = []
var _tilt := 0.0
var _tilt_to := 0.0
var _swing := SWING_SECONDS
var _clock := 0.0

## Builds `row`'s works for a lift whose deck is centred on `centre` at its bottom stop and climbs to `top` (m, parent space).
## `lines`: [{"from": Vector3, "hung": bool}], where each control's line starts.
func _init(set_row: Dictionary, model: String, colors: Dictionary, centre: Vector3, top: float, lines: Array, parent: Node3D) -> void:
	_row = set_row
	_bottom = centre.y
	_top = top
	_height = centre.y
	var root := Node3D.new()
	root.name = "LiftWorks"
	root.position = centre
	parent.add_child(root)
	for part: String in _row.get("still", []): Models.still(model, part, colors, root)
	if _row.has("tips"):
		_vessel = Models.moving(model, str(_row.tips.part), colors, root)
		_vessel.position = _point(_row.tips.at)
	if _row.has("pours"):
		_strand = Models.moving(model, str(_row.pours.part), colors, root)
		_splash = Models.moving(model, str(_row.pours.splash), colors, root)
	for line: Dictionary in lines: _tie(line, model, colors, root)
	_pose()

## The lift's deck now stands at `height`.
func show(height: float) -> void:
	var was := _tilt_to
	if is_equal_approx(height, _bottom): _tilt_to = 0.0
	elif is_equal_approx(height, _top) or height > _height: _tilt_to = 1.0
	elif height < _height: _tilt_to = 0.0
	# A lift set straight to a stop (a skip) has its vessel there at once.
	if absf(height - _height) > 0.5: _tilt = _tilt_to
	elif was != _tilt_to: _swing = 0.0
	_height = height
	_pose()

func moving() -> bool:
	return _tilt != _tilt_to or _swing < SWING_SECONDS or _tilt > FLOWS

func advance(delta: float) -> void:
	_clock += maxf(delta, 0.0)
	_swing = minf(_swing + maxf(delta, 0.0), SWING_SECONDS)
	_tilt = move_toward(_tilt, _tilt_to, maxf(delta, 0.0) / TIP_SECONDS)
	_pose()

func moving_parts() -> Array[Node3D]:
	var parts: Array[Node3D] = []
	for part: Node3D in [_vessel, _strand, _splash]:
		if part != null: parts.append(part)
	parts.append_array(_hung)
	return parts

func _pose() -> void:
	if _vessel != null: _vessel.rotation.x = deg_to_rad(float(_row.tips.degrees)) * smoothstep(0.0, 1.0, _tilt)
	if _strand != null:
		var mouth: Vector3 = _vessel.transform * _point(_row.pours.from)
		var share := clampf((_tilt - FLOWS) / (1.0 - FLOWS), 0.0, 1.0)
		var fall := maxf(mouth.y - (_height - _bottom), 0.05)
		_strand.visible = share > 0.0
		_splash.visible = share > 0.0
		_strand.position = mouth
		_strand.rotation.y = _clock * 3.0
		_strand.scale = Vector3(share, fall, share).max(Vector3.ONE * 0.001)
		_splash.position = Vector3(mouth.x, _height - _bottom, mouth.z)
		_splash.rotation.y = -_clock * 5.0
		_splash.scale = Vector3.ONE * maxf(share * (1.0 + 0.12 * sin(_clock * 17.0)), 0.001)
	var turn := 0.45 * exp(-2.2 * _swing) * sin(_swing * 8.0)
	for index in range(_hung.size()):
		var node := _hung[index]
		node.basis = (node.get_meta("rest") as Basis) * Basis(Vector3.RIGHT, turn * (1.0 - 0.2 * float(index % 3)))

## A line from a control up to the works, in short straight bits along its droop.
func _tie(line: Dictionary, model: String, colors: Dictionary, root: Node3D) -> void:
	var how: Dictionary = _row.line
	var from: Vector3 = Vector3(line.from) - root.position
	var to := _point(how.at)
	to.x += float(how.get("side", 0.0)) * (1.0 if from.x > to.x else -1.0)
	var long := from.distance_to(to)
	var droop := long * DROOP if bool(line.hung) else 0.0
	var material := Primitives.shared_material(colors[str(how.slot)])
	var at := func(share: float) -> Vector3: return from.lerp(to, share) - Vector3(0, droop * 4.0 * share * (1.0 - share), 0)
	var bits := BITS_OF_LINE if bool(line.hung) else 1
	for index in range(bits): Primitives.bar_between(at.call(float(index) / bits), at.call(float(index + 1) / bits), float(how.get("width", 0.03)), material, root)
	if not bool(line.hung): return
	var things: Array = how.get("hung", [])
	for index in range(things.size()):
		var node := Models.moving(model, str(things[index]), colors, root)
		node.position = at.call((float(index) + 1.0) / (float(things.size()) + 1.0))
		node.basis = Basis(Vector3.UP, atan2(-(to.z - from.z), to.x - from.x))
		node.set_meta("rest", node.basis)
		_hung.append(node)

static func _point(at: Array) -> Vector3: return Vector3(at[0], at[1], at[2])
