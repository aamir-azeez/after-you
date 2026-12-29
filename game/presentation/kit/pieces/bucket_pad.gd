extends "res://presentation/kit/pieces/pad.gd"
## A pad that is the bucket at the bottom of a well (presentation/wishing_well_scenery.gd): a wide timber tub that rests on the
## pit's floor, with room for two pips, open at its east end where the way in walks onto its boards. Its rope runs up to a
## windlass on the cliff's face. Nobody in it, it stands SINK higher; whoever steps in weighs it down onto the floor, which turns
## the windlass, and the reel at the barrel's end hauls the rope to what the pad holds (haul()). It is a pad like any other:
## a pip stands on its boards (footing()), an item rests on them (top()) and a throw's icon lies on them (kit/throw_mark.gd).
## Nothing here is raised high enough to walk under.
##
## The model is assets/models/well_bucket.glb (tools/blender/models/well_bucket.py); its parts' origins say where the rope ties,
## the barrel turns and the lost handle stands, so no measure is written twice.
##
## Cost: the tub is one batch and the windlass's barrel and reel another; both move only while somebody steps in or out.
const MODEL := "res://assets/models/well_bucket.glb"
const COLORS := {"wood": Color("a07850"), "wood_light": Color("b58a5e"), "wood_dark": Color("6b5040"), "metal": Color("5d646b"), "rope": Parts.ROPE_TAN, "grip": Parts.GRIP}
## The tub's boards, half their length and width (m; the model's EAST and HALF).
const FLOOR := Vector2(0.525, 0.66)
## How high the boards' top lies over the pit's floor while somebody is in it, and how much higher with nobody (m).
const SUNK := 0.035
const SINK := 0.06
## The barrel's radius where the tub's rope lies on it, the reel's where the hauling rope does, and how far off the barrel's
## middle the reel sits (m).
const BARREL := 0.045
const REEL := 0.15
const REEL_OUT := Vector2(-0.45, 0.49)
const LINE := 0.024
## The lit frame on the boards: how far inside the walls, how thick and how high (m).
const RIM_IN := 0.07
const RIM_WIDE := 0.035
const RIM_TALL := 0.02

var _tub_rope: MeshInstance3D
var _lass: Node3D
var _reel: Node3D
## Where the hauling rope runs to (parent space).
var _to := Vector3.ZERO

## The tub with its boards' middle over `middle` (on the pit's floor), for the pad at `pad_at`; its windlass on the face of a
## cliff whose top is `top` high and whose face lies at z `face` (all in `parent`'s space, m).
static func hang(middle: Vector3, pad_at: Vector3, radius_m: float, top: float, face: float, parent: Node3D, options: Dictionary = {}) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/bucket_pad.gd").new()
	piece._hang(middle, pad_at, radius_m, Vector3(middle.x, top, face), parent, options)
	return piece

func _hang(middle: Vector3, pad_at: Vector3, radius_m: float, cliff: Vector3, parent: Node3D, options: Dictionary) -> void:
	style = "bucket"
	at = pad_at
	radius = radius_m
	half_size = FLOOR
	_root("RopeBucket_" + str(options.get("id", "")), middle, parent, false)
	anchor = root
	root.add_to_group(FOOTING_GROUP)
	root.set_meta(FOOTING_META, self)
	_dish = Node3D.new()
	_dish.name = "Tub"
	root.add_child(_dish)
	for part: String in ["bucket_tub", "bucket_tie", "bucket_peg"]: Models.still(MODEL, part, COLORS, _dish)
	rim = Parts.Primitives.mesh_node(Parts.Primitives.frame_mesh((FLOOR - Vector2.ONE * RIM_IN) * 2.0, RIM_WIDE, RIM_TALL), Parts.Primitives.shared_material(Parts.owner_color(str(options.get("owner", "")))), Vector3(0, RIM_TALL * 0.5, 0), _dish)
	StaticBatch.fold(_dish, [self])
	var frame := Models.still(MODEL, "lass_frame", COLORS, parent)
	frame.position = cliff
	ContactShadows.raised(frame)
	_lass = Node3D.new()
	_lass.name = "WindlassDrum"
	_lass.position = cliff + Models.transform(MODEL, "lass_drum").origin
	parent.add_child(_lass)
	Models.still(MODEL, "lass_drum", COLORS, _lass, false)
	_reel = Models.still(MODEL, "lass_reel", COLORS, _lass, false)
	_reel.position.x = REEL_OUT.x
	ContactShadows.raised(_lass)
	_tub_rope = Parts.Primitives.mesh_node(Parts.Primitives.box_mesh(Vector3(LINE, 1.0, LINE)), Parts.Primitives.shared_material(ROPE_COLOR), Vector3(middle.x, 0, _lass.position.z - BARREL), parent)
	_tub_rope.name = "BucketRope"
	sink(0.0)

## Down onto the pit's floor by `share` (0 nobody in it, 1 somebody): the rope pays out and the windlass turns with it.
func sink(share: float) -> void:
	_dish.position.y = SUNK + SINK * (1.0 - share)
	var tie := tie_point()
	_tub_rope.position.y = (_lass.position.y + tie.y) * 0.5
	_tub_rope.scale.y = maxf(_lass.position.y - tie.y, 0.001)
	_lass.rotation.x = -SINK * share / BARREL

## The world says when it is held; how far down it is, is sink()'s.
func set_held(on: bool, _immediate: bool = false) -> void:
	_held = on

func top() -> float:
	return _dish.position.y

## The part that sinks, for what rides on it.
func tub() -> Node3D:
	return _dish

## Where its rope ties, and where the lost handle stands on its front rim (parent space).
func tie_point() -> Vector3:
	return root.position + _dish.position + Models.transform(MODEL, "bucket_tie").origin

func peg_point() -> Vector3:
	return root.position + _dish.position + Models.transform(MODEL, "bucket_peg").origin

## The rope the pad holds something by: from the reel, set at the barrel's end nearer `to` (parent space), to a brass eye there.
## relay_rope() lays it again as `to` moves.
func haul(to: Vector3, parent: Node3D) -> MeshInstance3D:
	_reel.position.x = REEL_OUT.x if to.x < _lass.position.x else REEL_OUT.y
	_to = to
	return tie_rope(to, parent, LINE)

func relay_rope(bar: MeshInstance3D, to: Vector3) -> void:
	_to = to
	super.relay_rope(bar, to)

## Where the hauling rope leaves the reel: the side that winds it in as the tub sinks, just touching the turns on it.
func rope_point() -> Vector3:
	var middle := _lass.position + Vector3(_reel.position.x, 0, 0)
	var way := Vector2(_to.z - middle.z, _to.y - middle.y)
	var out := way.normalized().rotated(acos(clampf(REEL / maxf(way.length(), REEL), 0.0, 1.0))) * REEL
	return middle + Vector3(0, out.y, out.x)

func moving() -> bool:
	return false

func moving_parts() -> Array[Node3D]:
	return [rim, _dish, _lass, _tub_rope]
