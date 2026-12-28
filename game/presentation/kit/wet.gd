extends Node3D
## What drips off a wet character: small drops hang under it and fall, and each leaves a wet spot where it lands, which stays
## there and dries away. Nothing wet goes along with it: walking, it leaves a line of spots behind, a drop every EVERY metres of
## its way; standing, they land round its feet and make a small wet patch that stays when it goes.
##
## Any character has it with "drips": true in its file (assets/characters/), or for a while as a part of kit/talker.gd
## (show_parts({"Wet": true})), which moves it on. A spot lies on the ground drawn at its feet (kit/surfaces.gd ground_at): a drop
## over water, a ladder or a crossing leaves nothing. What falls depends on the way it went alone, so it falls the same each
## time; a jump of its place (a scene skipped, a turn begun again) dries everything and starts again.
##
## The spots are marks of kit/trail_kit.gd and the drops one more MultiMesh: a fixed number of each, made once. Reduce motion
## has the spots without the falling.
const Primitives = preload("res://presentation/kit/primitives.gd")
const TrailKit = preload("res://presentation/kit/trail_kit.gd")
const Surfaces = preload("res://presentation/kit/surfaces.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const FootprintTrail = preload("res://presentation/kit/footprint_trail.gd")
const WATER := Color("a9d8e6")
const SHINE := 0.15
const SPOTS := {"id": "wet_spot", "shape": &"puddle", "width": 0.3, "colors": [Color("8cc4d6"), Color("9accdb")], "life": 6.5, "drift": 0.0, "spin": 0.0}
## A spot's size, of the widest: under one that walks, and under one that stands.
const WALKED := Vector2(0.4, 0.75)
const STOOD := Vector2(0.6, 1.0)
## Where the drops hang (metres, facing +z): under the elbows, the tail and what is held in front.
const FROM: Array[Vector3] = [Vector3(-0.17, 0.2, 0.08), Vector3(0.04, 0.16, 0.2), Vector3(0.16, 0.2, 0.05), Vector3(-0.03, 0.12, -0.12)]
const DROP := 0.017
const EVERY := 0.26
const ROUND := 0.8
## A drop hangs and swells for this share of the wait before it falls.
const HANGS := 0.5
const GRAVITY := 9.8
## A step (metres) longer than this is a placement.
const JUMP := 0.7
## A spot lies this far (metres) inside its floor, so none hangs over the edge.
const INSIDE := 0.1

var _walk: RefCounted
var _drops: MultiMesh
var _last := Vector3.INF
## The share of the wait for the next drop that has gone by, and how many fell.
var _ripe := 0.0
var _fell := 0
## Each falling drop: where it let go, its seconds since (below 0: none), and the height it falls to with its spot's size (0: none).
var _starts := PackedVector3Array()
var _ages := PackedFloat32Array()
var _lands := PackedVector2Array()

func _init() -> void:
	name = "Wet"
	_starts.resize(FROM.size())
	_ages.resize(FROM.size())
	_ages.fill(-1.0)
	_lands.resize(FROM.size())
	_walk = TrailKit.lay(self, SPOTS)
	_drops = MultiMesh.new()
	_drops.transform_format = MultiMesh.TRANSFORM_3D
	_drops.mesh = Primitives.cached_built("wet_drop", _bead)
	# One more than fall: the one that hangs.
	_drops.instance_count = FROM.size() + 1
	var draw := MultiMeshInstance3D.new()
	draw.name = "Drops"
	draw.top_level = true
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draw.material_override = Primitives.shared_material(WATER, SHINE)
	draw.multimesh = _drops
	draw.custom_aabb = FootprintTrail.BOUNDS
	add_child(draw)
	_dry()

static func _bead() -> Mesh:
	var bead := Primitives.sphere_mesh(DROP)
	bead.radial_segments = 6
	bead.rings = 3
	return bead

func _dry() -> void:
	_walk.clear()
	_ripe = 0.0
	_fell = 0
	_ages.fill(-1.0)
	for index in _drops.instance_count: _drops.set_instance_transform(index, FootprintTrail.GONE)

func advance(delta: float, reduced: bool) -> void:
	if not is_inside_tree(): return
	var at := global_position
	var went := Vector2(at.x - _last.x, at.z - _last.z).length() if _last != Vector3.INF else INF
	if went > JUMP or absf(at.y - _last.y) > JUMP: _dry()
	else: _ripe += went / EVERY + delta / ROUND
	_last = at
	_walk.step(delta, reduced)
	for index in _ages.size():
		if _ages[index] >= 0.0: _fall(index, delta)
	if _ripe >= 1.0:
		_ripe = fmod(_ripe, 1.0)
		_let_go(went > EVERY * delta / ROUND, reduced)
	var grown := smoothstep(1.0 - HANGS, 1.0, _ripe)
	_drops.set_instance_transform(FROM.size(), FootprintTrail.GONE if reduced or grown <= 0.0 else _shape(global_transform * FROM[_fell % FROM.size()], grown, 1.35))

## The drop that hangs comes loose; it no longer goes along.
func _let_go(walks: bool, reduced: bool) -> void:
	var index := _fell % FROM.size()
	var from := global_transform * FROM[index]
	var sizes := WALKED if walks else STOOD
	var under := Vector3(from.x, global_position.y, from.z)
	var ground := Surfaces.ground_at(get_tree().get_nodes_in_group(ContactShadows.GROUND_GROUP), under, INSIDE)
	_lands[index] = Vector2(under.y, 0.0) if ground == null else Vector2(ground.global_position.y, lerpf(sizes.x, sizes.y, fmod(_fell * 0.618034, 1.0)))
	_starts[index] = from
	_ages[index] = 0.0
	_fell += 1
	if reduced: _land(index)

func _fall(index: int, delta: float) -> void:
	_ages[index] += delta
	var from := _starts[index]
	var high := from.y - 0.5 * GRAVITY * _ages[index] * _ages[index]
	if high <= _lands[index].x: _land(index)
	else: _drops.set_instance_transform(index, _shape(Vector3(from.x, high, from.z), 1.0, 1.8))

func _land(index: int) -> void:
	_ages[index] = -1.0
	_drops.set_instance_transform(index, FootprintTrail.GONE)
	if _lands[index].y > 0.0: _walk.drop(Vector3(_starts[index].x, _lands[index].x + FootprintTrail.LIFT, _starts[index].z), 0.0, 0.0, _lands[index].y)

static func _shape(at: Vector3, grown: float, long: float) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3(grown, grown * long, grown)), at)
