extends "res://presentation/kit/pieces/piece.gd"
## World kit: a rope raft (rules 20's rope_raft block), in one of its styles
## (content/dressing/prop_styles.gd "raft"; piece_styles.gd picks which, by
## the platform's id).
##
##   "logs": a raft of lashed logs exactly the size of its stops, its top at
##       their walking height, with a short mast post at one corner. A rope
##       runs taut between a post beyond each end stop, through the mast's
##       ring, so the raft is plainly pulled along it.
##
## The raft (`root`) stands at the stop the snapshot opens and eases there
## from where it is at RATE, the live pip riding it (the simulation moves the
## pip at once; the spirit follows). Every stop has the same size, so one raft
## fits them all. It drifts OVER past a stop as it arrives and settles back
## (Motion.arrival), then rests exactly on the stop.
const STYLES := ["logs"]
const Models = preload("res://presentation/kit/models.gd")
const MooringPost = preload("res://presentation/kit/mooring_post.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const WaterlineFoam = preload("res://presentation/kit/waterline_foam.gd")
const MODEL := "res://assets/models/raft.glb"
const LOG := Color("8a6a4c")
const LASHING := Color("c9b48a")
const ROPE := Color("c9b48a")
## Metres a second the raft travels, the simulation's own pace for it.
const RATE := PiecesRules.RAFT_CM_A_SECOND / 100.0
## How far past its stop the raft drifts as it arrives (m).
const OVER := 0.02

var _stops: Array[Vector3] = []
var _target := Vector3.ZERO
## The way the raft was going as it arrived.
var _heading := Vector3.ZERO
## The water the raft floats on (NAN: it is told none, so it has no foam) and its hull's waterline foam
## (kit/waterline_foam.gd), made when it is first told; its footprint and its own clock, which runs while it travels.
var _level := NAN
var _waterline: RefCounted
var _hull := Vector2.ZERO
var _time := 0.0

## A raft in `style` over `stops` (each the stop's centre at its walking
## height, parent space) of `size` (x, z metres) under `parent`, at stop 0.
static func build(raft_style: String, stops: Array[Vector3], size: Vector2, parent: Node3D) -> RefCounted:
	var piece: RefCounted = load("res://presentation/kit/pieces/raft.gd").new()
	piece._make(raft_style if raft_style in STYLES else "logs", stops, size, parent)
	return piece

## Shows the raft at stop `index`: eased there, or at once.
func set_value(index: int, immediate: bool = false) -> void:
	if index < 0 or index >= _stops.size(): return
	if _stops[index] != _target or immediate: _stop_arrival()
	_target = _stops[index]
	if immediate:
		root.position = _target
		_foam()

## Tells the raft where its water stands (m, the parent's space), now and whenever it moves (the water kit's ride): the
## raft's hull foams where it meets the surface, whatever stop it rests at.
func set_level(level: float) -> void:
	_level = level
	_foam()

## Keeps the hull's ring on the surface under the raft (it travels, and a stop may stand at another height).
func _foam() -> void:
	if is_nan(_level): return
	if _waterline == null: _waterline = WaterlineFoam.afloat(root, _hull, 0.15)
	_waterline.lift_to(0, _level - root.position.y + WaterlineFoam.FOAM_LIFT)

func moving() -> bool:
	return _arriving() or root.position != _target

func advance(delta: float) -> void:
	if not moving(): return
	_time += maxf(delta, 0.0)
	if _waterline != null: _waterline.set_clock(NAN if reduced_motion else _time)
	if _arriving():
		root.position = _target + _heading * _arrival_step(delta)
		_foam()
		return
	var was := root.position
	root.position = root.position.move_toward(_target, maxf(delta, 0.0) * RATE)
	if root.position.is_equal_approx(_target):
		root.position = _target
		_heading = (_target - was).normalized()
		_arrive(OVER)
	_foam()

func moving_parts() -> Array[Node3D]:
	return [root]

func _make(raft_style: String, stops: Array[Vector3], size: Vector2, parent: Node3D) -> void:
	style = raft_style
	_stops = stops
	_target = stops[0]
	_hull = size
	_root("Raft_" + raft_style, stops[0], parent, false)
	anchor = root
	# The log raft model (built 1.0 by 0.8 m, logs along x), stretched to the
	# stop with its logs along the stop's long side.
	var across_x := size.x <= size.y
	var deck := Models.moving(MODEL, "raft", {"log_a": LOG, "log_b": LOG.darkened(0.07), "lashing": LASHING, "bearer": Parts.TIMBER_DARK}, root)
	deck.scale = Vector3(maxf(size.x, size.y) / 1.0, 1.0, minf(size.x, size.y) / 0.8)
	if across_x: deck.rotation.y = PI / 2.0
	# The mast at the corner nearest the rope's line, and the rope between
	# two posts just beyond the first and last stops, through its ring.
	var corner := Vector3(size.x * 0.5 - 0.06, 0, -size.y * 0.5 + 0.06)
	var first := stops[0] + corner + Vector3(0, 0.6, 0)
	var last := stops[stops.size() - 1] + corner + Vector3(0, 0.6, 0)
	var line := (last - first)
	var mast := Models.moving(MODEL, "raft_mast", {"mast": Parts.TIMBER_DARK, "ring": Parts.IRON}, root)
	mast.position = corner
	# The ring faces along the rope's line.
	if Vector2(line.x, line.z).length() > 0.01: mast.rotation.y = atan2(line.x, line.z)
	var dir := line.normalized()
	var reach := dir * 0.5
	# A mooring post beyond each end, its rope wound on and leaving toward the other
	# post, the line's rope running between the two tails at the ring's height.
	var ends: Array[Vector3] = []
	for index in 2:
		var toward := dir if index == 0 else -dir
		var foot: Vector3 = (first - reach if index == 0 else last + reach) - Vector3(0, MooringPost.TIE.y, 0)
		MooringPost.build(parent, foot, toward, Parts.TIMBER, Parts.TIMBER_DARK, ROPE)
		ends.append(MooringPost.tie_point(foot, toward))
	var rope := Parts.box(Vector3(0.02, 0.02, ends[0].distance_to(ends[1])), ROPE, (ends[0] + ends[1]) * 0.5, parent)
	if line.length() > 0.01: rope.basis = Basis.looking_at(dir, Vector3.UP if absf(line.normalized().y) < 0.99 else Vector3.RIGHT)
