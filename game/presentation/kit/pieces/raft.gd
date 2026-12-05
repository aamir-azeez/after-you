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
const MODEL := "res://assets/models/raft.glb"
const LOG := Color("8a6a4c")
const LASHING := Color("c9b48a")
const ROPE := Color("b08a52")
## The line rope's thickness (m): 6 cm, so it reads across ten metres of water and fog.
const ROPE_THICK := 0.06
## Metres a second the raft travels, the simulation's own pace for it.
const RATE := PiecesRules.RAFT_CM_A_SECOND / 100.0
## How far past its stop the raft drifts as it arrives (m).
const OVER := 0.02
## A rope wheel this near a rope end (m, over the floor) is where that end is tied. The rope meets
## its drum (selector.gd ROPE_WHEEL_AT, drum radius 0.08 and 0.03 in front) a little under its centre,
## on the side the rope comes from.
const WHEEL_NEAR := 0.9
const DRUM_HEIGHT := 0.62
const DRUM_FRONT := 0.05
const DRUM_REACH := 0.07

var _stops: Array[Vector3] = []
var _target := Vector3.ZERO
## The way the raft was going as it arrived.
var _heading := Vector3.ZERO

## A raft in `style` over `stops` (each the stop's centre at its walking
## height, parent space) of `size` (x, z metres) under `parent`, at stop 0.
## `wheels`: the floor spots (parent space) of rope wheels (kit/pieces/selector.gd): a rope end that falls
## within WHEEL_NEAR of one winds onto that wheel's drum, which takes the place of the mooring post.
static func build(raft_style: String, stops: Array[Vector3], size: Vector2, parent: Node3D, wheels: Array[Vector3] = []) -> RefCounted:
	var piece: RefCounted = load("res://presentation/kit/pieces/raft.gd").new()
	piece._make(raft_style if raft_style in STYLES else "logs", stops, size, parent, wheels)
	return piece

## Shows the raft at stop `index`: eased there, or at once.
func set_value(index: int, immediate: bool = false) -> void:
	if index < 0 or index >= _stops.size(): return
	if _stops[index] != _target or immediate: _stop_arrival()
	_target = _stops[index]
	if immediate: root.position = _target

func moving() -> bool:
	return _arriving() or root.position != _target

func advance(delta: float) -> void:
	if not moving(): return
	if _arriving():
		root.position = _target + _heading * _arrival_step(delta)
		return
	var was := root.position
	root.position = root.position.move_toward(_target, maxf(delta, 0.0) * RATE)
	if root.position.is_equal_approx(_target):
		root.position = _target
		_heading = (_target - was).normalized()
		_arrive(OVER)

func moving_parts() -> Array[Node3D]:
	return [root]

func _make(raft_style: String, stops: Array[Vector3], size: Vector2, parent: Node3D, wheels: Array[Vector3] = []) -> void:
	style = raft_style
	_stops = stops
	_target = stops[0]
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
		var wheel := _wheel_near(wheels, foot)
		if wheel.is_finite():
			# The rope winds straight onto the wheel's drum: no post beside it.
			ends.append(wheel + Vector3(0, DRUM_HEIGHT, DRUM_FRONT) + Vector3(toward.x, 0, toward.z).normalized() * DRUM_REACH)
			continue
		MooringPost.build(parent, foot, toward, Parts.TIMBER, Parts.TIMBER_DARK, ROPE)
		ends.append(MooringPost.tie_point(foot, toward))
	var span: Vector3 = ends[1] - ends[0]
	var rope := Parts.box(Vector3(ROPE_THICK, ROPE_THICK, span.length()), ROPE, (ends[0] + ends[1]) * 0.5, parent)
	if span.length() > 0.01: rope.basis = Basis.looking_at(span.normalized(), Vector3.UP if absf(span.normalized().y) < 0.99 else Vector3.RIGHT)

## The spot of the first of `wheels` within WHEEL_NEAR (flat) of `foot`, else an infinite vector.
static func _wheel_near(wheels: Array[Vector3], foot: Vector3) -> Vector3:
	for wheel: Vector3 in wheels:
		if Vector2(wheel.x - foot.x, wheel.z - foot.z).length() <= WHEEL_NEAR: return wheel
	return Vector3(INF, INF, INF)
