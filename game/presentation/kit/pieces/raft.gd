extends "res://presentation/kit/pieces/piece.gd"
## World kit: a rope raft (rules 20's rope_raft block), in one of its styles
## (content/dressing/prop_styles.gd "raft"; piece_styles.gd picks which, by
## the platform's id).
##
##   "logs": a raft of lashed logs exactly the size of its stops, its top at
##       their walking height, with a short mast post at one corner. A rope
##       runs taut between a post beyond each end stop, through the mast's
##       ring, so the raft is plainly pulled along it. The mast stands on the
##       corner away from the floors its stops lie beside, so the rope runs
##       down the raft's far side, never across where pips step on and off.
##
##   a space set's kind (content/space/sets.gd): a "lift" one is that model on wheels of its own, with no rope or mast;
##       a "raft" one covers the roped raft.
##
## A raft that flies (no water) has its line run to the drum of a "crank" pad that works it from beyond an end, in
## that end's post's place; that line is re-laid through the mast's ring as the raft travels.
##
## The raft (`root`) stands at the stop the snapshot opens and eases there
## from where it is at RATE, the live pip riding it (the simulation moves the
## pip at once; the spirit follows). Every stop has the same size, so one raft
## fits them all. It drifts OVER past a stop as it arrives and settles back
## (Motion.arrival), then rests exactly on the stop.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Sets = preload("res://content/space/sets.gd")
const SpaceSet = preload("res://presentation/kit/space_set.gd")
const STYLES := ["logs"]
const Models = preload("res://presentation/kit/models.gd")
const MooringPost = preload("res://presentation/kit/mooring_post.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const WaterlineFoam = preload("res://presentation/kit/waterline_foam.gd")
const MODEL := "res://assets/models/raft.glb"
const LOG := Color("8a6a4c")
const LASHING := Parts.ROPE_TAN
const ROPE := Color("b08a52")
## The line rope's thickness (m): 6 cm, so it reads across ten metres of water and fog.
const ROPE_THICK := 0.06
## Metres a second the raft travels, the simulation's own pace for it (a platform's "pace_cm" sets `rate`).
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
## How far past the raft's end (m, along the rope) the post or wheel at each end stands.
const BEYOND := 0.3

var rate := RATE
var _stops: Array[Vector3] = []
var _target := Vector3.ZERO
## The way the raft was going as it arrived.
var _heading := Vector3.ZERO
## The indexes (into build's `wheels`) of the rope wheels its rope winds onto: their
## rope is this rope, so those wheels need no other link to the raft.
var wound: Array[int] = []
## The water the raft floats on (NAN: it is told none, so it has no foam) and its hull's waterline foam
## (kit/waterline_foam.gd), made when it is first told; its footprint and its own clock, which runs while it travels.
var _level := NAN
var _waterline: RefCounted
var _hull := Vector2.ZERO
var _time := 0.0
## A line that ends on a crank's drum: its holder, its two ends (parent space) and the mast's ring from `root`.
var _line: Node3D
var _ends: Array[Vector3] = []
var _ring := Vector3.ZERO

## A raft in `style` over `stops` (each the stop's centre at its walking
## height, parent space) of `size` (x, z metres) under `parent`, at stop 0.
## `wheels`: the floor spots (parent space) of rope wheels (kit/pieces/selector.gd): a rope end that falls
## within WHEEL_NEAR of one winds onto that wheel's drum, which takes the place of the mooring post.
## `shores`: for each stop, the way (x, z) from it to the floors it lies beside. `cranks`: "crank" pads
## (kit/pieces/pad.gd) that work it.
static func build(raft_style: String, stops: Array[Vector3], size: Vector2, parent: Node3D, wheels: Array[Vector3] = [], shores: Array[Vector2] = [], cranks: Array = []) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/raft.gd").new()
	piece._make(raft_style if raft_style in STYLES or Sets.fits("raft", raft_style) else "logs", stops, size, parent, wheels, shores, cranks)
	return piece

## Shows the raft at stop `index`: eased there, or at once.
func set_value(index: int, immediate: bool = false) -> void:
	if index < 0 or index >= _stops.size(): return
	if _stops[index] != _target or immediate: _stop_arrival()
	_target = _stops[index]
	if immediate:
		root.position = _target
		_moved()

## Tells the raft where its water stands (m, the parent's space), now and whenever it moves (the water kit's ride): the
## raft's hull foams where it meets the surface, whatever stop it rests at.
func set_level(level: float) -> void:
	_level = level
	_foam()

## The raft has moved: its foam and its threaded line go with it.
func _moved() -> void:
	_foam()
	_thread()

## Lays each half of a crank's line from its end to the mast's ring.
func _thread() -> void:
	if _line == null: return
	for index in 2:
		var along: Vector3 = root.position + _ring - _ends[index]
		var bar := _line.get_child(index) as Node3D
		bar.position = _ends[index] + along * 0.5
		bar.basis = Basis.looking_at(along, Vector3.UP) * Basis.from_scale(Vector3(1, 1, along.length()))

## Keeps the hull's ring on the surface under the raft (it travels, and a stop may stand at another height).
func _foam() -> void:
	if is_nan(_level): return
	if _waterline == null:
		_waterline = WaterlineFoam.afloat(root, _hull, 0.15, Vector2.ZERO, _level - root.position.y)
		# Its deck is at the walking height: the mast over it is no part of the hull.
		_waterline.top = 0.0
	_waterline.ride(_level - root.position.y)

func moving() -> bool:
	return _arriving() or root.position != _target

func advance(delta: float) -> void:
	if not moving(): return
	_time += maxf(delta, 0.0)
	if _waterline != null: _waterline.set_clock(NAN if reduced_motion else _time)
	if _arriving():
		root.position = _target + _heading * _arrival_step(delta)
		_moved()
		return
	var was := root.position
	root.position = root.position.move_toward(_target, maxf(delta, 0.0) * rate)
	if root.position.is_equal_approx(_target):
		root.position = _target
		_heading = (_target - was).normalized()
		_arrive(OVER)
	_moved()

func moving_parts() -> Array[Node3D]:
	return [root] if _line == null else [root, _line]

func _make(raft_style: String, stops: Array[Vector3], size: Vector2, parent: Node3D, wheels: Array[Vector3] = [], shores: Array[Vector2] = [], cranks: Array = []) -> void:
	style = raft_style
	_stops = stops
	_target = stops[0]
	_hull = size
	_root("Raft_" + raft_style, stops[0], parent, false)
	anchor = root
	if Sets.row(raft_style).has("lift"):
		var made: Array = Sets.row(raft_style).lift
		SpaceSet.build(root, {"kind": raft_style, "whole": true}, 1.0, true)
		root.scale = Vector3(size.x / float(made[0]), 1.0, size.y / float(made[1]))
		return
	# The log raft model (built 1.0 by 0.8 m, logs along x), stretched to the
	# stop with its logs along the stop's long side.
	var across_x := size.x <= size.y
	if style in STYLES:
		var deck := Models.moving(MODEL, "raft", {"log_a": LOG, "log_b": LOG.darkened(0.07), "lashing": LASHING, "bearer": Parts.TIMBER_DARK}, root)
		deck.scale = Vector3(maxf(size.x, size.y) / 1.0, 1.0, minf(size.x, size.y) / 0.8)
		if across_x: deck.rotation.y = PI / 2.0
	else:
		var own := Node3D.new()
		root.add_child(own)
		SpaceSet.build(own, {"kind": style, "whole": true}, 1.0, true)
		var covers: Array = Sets.row(style).raft
		own.scale = Vector3(size.x / float(covers[0]), 1.0, size.y / float(covers[1]))
	# The mast at the corner away from the shores, and the rope between two
	# posts just beyond the raft at the first and last stops, through its ring.
	var side := _far_side(shores)
	var corner := Vector3(side.x * (size.x * 0.5 - 0.06), 0, side.y * (size.y * 0.5 - 0.06))
	var first := stops[0] + corner + Vector3(0, 0.6, 0)
	var last := stops[stops.size() - 1] + corner + Vector3(0, 0.6, 0)
	var line := (last - first)
	var mast := Models.moving(MODEL, "raft_mast", {"mast": Parts.TIMBER_DARK, "ring": Parts.IRON}, root)
	mast.position = corner
	# The ring faces along the rope's line.
	if Vector2(line.x, line.z).length() > 0.01: mast.rotation.y = atan2(line.x, line.z)
	var dir := line.normalized()
	# How far the raft reaches behind its ring and ahead of it, along the rope.
	var behind := 0.0
	var ahead := 0.0
	for sx: float in [-0.5, 0.5]:
		for sz: float in [-0.5, 0.5]:
			var along := Vector2(dir.x, dir.z).dot(Vector2(sx * size.x - corner.x, sz * size.y - corner.z))
			behind = maxf(behind, -along)
			ahead = maxf(ahead, along)
	# A mooring post beyond each end, its rope wound on and leaving toward the other
	# post, the line's rope running between the two tails at the ring's height.
	var ends: Array[Vector3] = []
	var cranked := false
	for index in 2:
		var toward := dir if index == 0 else -dir
		var foot: Vector3 = (first - dir * (behind + BEYOND) if index == 0 else last + dir * (ahead + BEYOND)) - Vector3(0, MooringPost.TIE.y, 0)
		var crank: RefCounted = _crank_beyond(cranks, (first - dir * behind) if index == 0 else (last + dir * ahead), -toward)
		if crank != null:
			crank.face(last if index == 0 else first)
			ends.append(crank.rope_point())
			cranked = true
			continue
		var near := _wheel_near(wheels, foot)
		if near >= 0:
			var wheel := wheels[near]
			wound.append(near)
			# The rope winds straight onto the wheel's drum: no post beside it.
			ends.append(wheel + Vector3(0, DRUM_HEIGHT, DRUM_FRONT) + Vector3(toward.x, 0, toward.z).normalized() * DRUM_REACH)
			continue
		MooringPost.build(parent, foot, toward, Parts.TIMBER, Parts.TIMBER_DARK, ROPE)
		ends.append(MooringPost.tie_point(foot, toward))
	if cranked:
		_line = Node3D.new()
		_line.name = "RaftLine"
		parent.add_child(_line)
		_ends = ends
		_ring = corner + Vector3(0, 0.6, 0)
		for index in 2: Parts.box(Vector3(ROPE_THICK, ROPE_THICK, 1.0), ROPE, Vector3.ZERO, _line)
		_thread()
		return
	var span: Vector3 = ends[1] - ends[0]
	var rope := Parts.box(Vector3(ROPE_THICK, ROPE_THICK, span.length()), ROPE, (ends[0] + ends[1]) * 0.5, parent)
	if span.length() > 0.01: rope.basis = Basis.looking_at(span.normalized(), Vector3.UP if absf(span.normalized().y) < 0.99 else Vector3.RIGHT)

## The first of `cranks` that stands past the raft's end `edge`, going `outward` along the line, else null.
static func _crank_beyond(cranks: Array, edge: Vector3, outward: Vector3) -> RefCounted:
	for crank: RefCounted in cranks:
		if Vector2(crank.at.x - edge.x, crank.at.z - edge.z).dot(Vector2(outward.x, outward.z)) > 0.0: return crank
	return null

## The index of the first of `wheels` within WHEEL_NEAR (flat) of `foot`, else -1.
static func _wheel_near(wheels: Array[Vector3], foot: Vector3) -> int:
	for index in range(wheels.size()):
		if Vector2(wheels[index].x - foot.x, wheels[index].z - foot.z).length() <= WHEEL_NEAR: return index
	return -1

## The corner (x, z signs) of the raft away from `shores` (each stop's way to the
## floors beside it): the side pips never step over. Ties keep (+x, -z).
static func _far_side(shores: Array[Vector2]) -> Vector2:
	var best := Vector2(1, -1)
	var best_score := -INF
	for side: Vector2 in [Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(-1, 1)]:
		var score := 0.0
		for shore: Vector2 in shores: score -= side.dot(shore)
		if score > best_score + 0.001:
			best = side
			best_score = score
	return best
