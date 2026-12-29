extends "res://presentation/kit/pieces/pad.gd"
## A pad that is the bucket at the bottom of a well (presentation/wishing_well_scenery.gd): a round tub of staves that rests on the
## pit's floor, with room for two pips. One bail stands up behind the pips, and its rope runs up to the windlass on the well's
## round rim. Nobody in it, it stands SINK higher, or hangs up under the well's mouth (option "hangs"); whoever steps in
## weighs it down onto the floor, which turns the windlass, and the same drum hauls the rope to what the pad holds (haul()). It is
## a pad like any other: a pip stands on its boards (footing()), an item rests on them (top()) and a throw's icon lies on them
## (kit/throw_mark.gd). Whoever rides it down is lift() over the pit's floor. In the east its staves are leaves: closed they
## stand with the rest, and when the way in comes they fold out over the rim, in one slope with the boards inside them (open_way()).
##
## The model is assets/models/well_bucket.glb (tools/blender/models/well_bucket.py); its parts' origins say where the rope ties,
## the drum turns and the lost handle lies, so no measure is written twice.
##
## Cost: the tub is one batch and the windlass's drum another; both move only while somebody steps in or out.
const MODEL := "res://assets/models/well_bucket.glb"
const COLORS := {"wood": Color("a07850"), "wood_light": Color("b58a5e"), "wood_dark": Color("6b5040"), "metal": Color("5d646b"), "rope": Parts.ROPE_TAN}
## The boards' radius, and where the ones that slope up to the way in begin (m from the middle; the model's FLOOR, NOTCH).
const FLOOR := 0.70
const NOTCH := 0.27
## The staves that fold out for the way in: how many, over which angles (degrees, 0 east, 90 front; the model's LEAVES, GATE),
## how far (degrees) they turn up from the slope to stand with the others, how far out they reach and what slope they lie at.
const LEAVES := 4
const GATE := [-14.0, 44.0]
const LEAF_UP := 82.6
const WAY_END := 0.93
const WAY_SLOPE := 16.3
## How high the boards' top lies over the pit's floor while somebody is in it, and how much higher with nobody (m).
const SUNK := 0.035
const SINK := 0.06
## How much higher it hangs under the well's mouth: its bail just short of the drum.
const HANG := 0.80
## The drum's radius with its rope on (m), and where along it from its middle the hauling rope winds on: in the west
## on a spool outside the post, so it runs straight down to the stair, clear of the bucket and of who hops in.
const DRUM := 0.087
const TURNS_WEST := -0.885
const TURNS_EAST := 0.55
const LINE := 0.028
## How the lost handle stands in its cradle: its grip turned along the rim, leaning out over the stone, and this much bigger
## than in the hands, so it is seen from the game's camera.
const PEG_TURN := 78.0
const PEG_LEAN := 72.0
const PEG_SIZE := 2.0

var _tub_rope: MeshInstance3D
var _lass: Node3D
var _turns: Node3D
var _ramp: Node3D
var _leaves: Array[Node3D] = []
## How much higher it is with nobody in it (m).
var _rise := SINK
## Where the hauling rope runs to (parent space).
var _to := Vector3.ZERO

## The tub with its boards' middle over `middle` (on the pit's floor), for the pad at `pad_at`; its windlass on the
## cliff's top, `top` high over it (all in `parent`'s space, m).
static func hang(middle: Vector3, pad_at: Vector3, radius_m: float, top: float, parent: Node3D, options: Dictionary = {}) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/bucket_pad.gd").new()
	piece._hang(middle, pad_at, radius_m, Vector3(middle.x, top, middle.z), parent, options)
	return piece

func _hang(middle: Vector3, pad_at: Vector3, radius_m: float, cliff: Vector3, parent: Node3D, options: Dictionary) -> void:
	style = "bucket"
	at = pad_at
	radius = radius_m
	_root("RopeBucket_" + str(options.get("id", "")), middle, parent, false)
	anchor = root
	root.add_to_group(FOOTING_GROUP)
	root.set_meta(FOOTING_META, self)
	_dish = Node3D.new()
	_dish.name = "Tub"
	root.add_child(_dish)
	for part: String in ["bucket_tub", "bucket_tie", "bucket_peg"]: Models.still(MODEL, part, COLORS, _dish)
	var lit: Color = Parts.owner_color(str(options.get("owner", "")))
	rim = Parts.Primitives.mesh_node(Models.painted(MODEL, "bucket_mark", {"mark": Color.WHITE}), Parts.Primitives.shared_material(lit), Models.transform(MODEL, "bucket_mark").origin, _dish)
	StaticBatch.fold(_dish, [self])
	_lay_way()
	if bool(options.get("hangs", false)): _rise = HANG
	var frame := Models.still(MODEL, "lass_frame", COLORS, parent)
	frame.position = cliff
	ContactShadows.raised(frame)
	_lass = Node3D.new()
	_lass.name = "WindlassDrum"
	_lass.position = cliff + Models.transform(MODEL, "lass_drum").origin
	parent.add_child(_lass)
	Models.still(MODEL, "lass_drum", COLORS, _lass, false)
	_turns = Models.still(MODEL, "lass_turns", COLORS, _lass, false)
	_turns.position.x = TURNS_WEST
	ContactShadows.raised(_lass)
	_tub_rope = Parts.Primitives.mesh_node(Parts.Primitives.box_mesh(Vector3(LINE, 1.0, LINE)), Parts.Primitives.shared_material(ROPE_COLOR), Vector3(middle.x, 0, _lass.position.z - DRUM), parent)
	_tub_rope.name = "BucketRope"
	sink(0.0)

## Down onto the pit's floor by `share` (0 nobody in it, 1 somebody): the rope pays out and the windlass turns with it.
func sink(share: float) -> void:
	_dish.position.y = SUNK + _rise * (1.0 - share)
	var tie := tie_point()
	_tub_rope.position.y = (_lass.position.y + tie.y) * 0.5
	_tub_rope.scale.y = maxf(_lass.position.y - tie.y, 0.001)
	_lass.rotation.x = -_rise * share / DRUM

## The world says when it is held; how far down it is, is sink()'s.
func set_held(on: bool, _immediate: bool = false) -> void:
	_held = on

func top() -> float:
	return _dish.position.y

## Its boards lift whoever is over them, round as they are, and up the way in's slope to the end of its leaves.
func footing(point: Vector3) -> float:
	var local := root.to_local(point)
	var sloped := local.x > NOTCH and _ramp.rotation.z > 0.0
	if not root.is_visible_in_tree() or Vector2(local.x, local.z).length() > (WAY_END if sloped else FLOOR): return 0.0
	var boards := top() + ((local.x - NOTCH) * tan(_ramp.rotation.z) if sloped else 0.0)
	return boards - local.y if local.y >= boards - FOOTING_UNDER and local.y < boards else 0.0

## How far its boards are over where they stand on the pit's floor (m).
func lift() -> float:
	return _dish.position.y - SUNK

## Whether it hangs under the well's mouth while nobody has been in it.
func hangs() -> bool:
	return _rise == HANG

## The boards inside the way in, and the staves on their edge.
func _lay_way() -> void:
	_ramp = Models.still(MODEL, "bucket_ramp", COLORS, _dish, false)
	_ramp.position.x = NOTCH
	var other := COLORS.merged({"wood": COLORS.wood_light}, true)
	var wide: float = (GATE[1] - GATE[0]) / LEAVES
	for index in range(LEAVES):
		var way := deg_to_rad(GATE[0] + wide * (index + 0.5))
		var leaf := Models.still(MODEL, "bucket_leaf", COLORS if index % 2 else other, _ramp, false)
		leaf.position = Vector3(cos(way) * FLOOR - NOTCH, 0, sin(way) * FLOOR)
		leaf.set_meta("way", way)
		_leaves.append(leaf)
	open_way(0.0)

## The way in `share` open (0 its staves stand closed, 1 they lie out over the rim).
func open_way(share: float) -> void:
	_ramp.rotation.z = deg_to_rad(WAY_SLOPE) * share
	for leaf: Node3D in _leaves: leaf.basis = Basis(Vector3.UP, -float(leaf.get_meta("way"))) * Basis(Vector3.BACK, deg_to_rad(LEAF_UP) * (1.0 - share))

## The part that sinks, for what rides on it.
func tub() -> Node3D:
	return _dish

## Where its rope ties, and how the lost handle stands on its front rim (parent space).
func tie_point() -> Vector3:
	return root.position + _dish.position + Models.transform(MODEL, "bucket_tie").origin

func peg_pose() -> Transform3D:
	var stands := Basis(Vector3.RIGHT, deg_to_rad(PEG_LEAN)) * Basis(Vector3.UP, deg_to_rad(PEG_TURN))
	return Transform3D(stands * Basis.from_scale(Vector3.ONE * PEG_SIZE), root.position + _dish.position + Models.transform(MODEL, "bucket_peg").origin)

## The rope the pad holds something by: from the drum's end nearer `to` (parent space) to the iron eye on `held`, the bar or post
## `to` lies in. relay_rope() lays it again as `to` moves.
func haul(to: Vector3, parent: Node3D, held: Node3D, held_at: Vector3) -> MeshInstance3D:
	_turns.position.x = TURNS_WEST if to.x < _lass.position.x else TURNS_EAST
	_to = to
	var eye := Models.still(MODEL, "rope_eye", COLORS, held, false)
	eye.position = held_at
	return tie_rope(to, parent, LINE)

func relay_rope(bar: MeshInstance3D, to: Vector3) -> void:
	_to = to
	super.relay_rope(bar, to)

## Where the hauling rope leaves the drum: the side that winds it in as the tub sinks, just touching the turns on it.
func rope_point() -> Vector3:
	var middle := _lass.position + Vector3(_turns.position.x, 0, 0)
	var way := Vector2(_to.z - middle.z, _to.y - middle.y)
	var out := way.normalized().rotated(acos(clampf(DRUM / maxf(way.length(), DRUM), 0.0, 1.0))) * DRUM
	return middle + Vector3(0, out.y, out.x)

func moving() -> bool:
	return false

func moving_parts() -> Array[Node3D]:
	return [rim, _dish, _lass, _tub_rope]
