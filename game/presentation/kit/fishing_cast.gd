extends Node3D
## The Fishing rod's line while a cast is out: from the tip of the rod (the pack's own "tool" part, pip_wear/ability_back.gd)
## to the pack's own float on the water, and then what is on the line rising out of it. It stands at the float. Drawn from the rules' cast alone (runtime.gd ability_view), so live play, a friend's replay and the memory
## show the same catch. Also the catches' models: one file, a part for each id in content/fishing_catches.json
## (tools/blender/models/fishing_catches.py), read the first time a catch is drawn and kept until SessionRelease (kit/models.gd).
const Abilities = preload("res://core/physical/abilities.gd")
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const AbilityBack = preload("res://presentation/pip_wear/ability_back.gd")

const CATCH_MODEL := "res://assets/models/fishing_catches.glb"
const CATCH_LOOKS := {
	"old_boot": {"leather": Color("8a5a3c"), "sole": Color("5a3b28"), "patch": Color("d8b07a")},
	"tin_can": {"tin": Color("b9c3c9"), "label": Color("d6473f"), "rim": Color("8a949c")},
	"starfish": {"star": Color("f58a3c"), "dot": Color("ffd9a0")},
	"fish": {"skin": Color("4fa8dc"), "belly": Color("dcefff"), "fin": Color("f6bb2f"), "eye": Color("2c2420")},
	"rubber_duck": {"body": Color("ffd23f"), "beak": Color("f5862e"), "eye": Color("2c2420")},
	"crab": {"shell": Color("e8504a"), "claw": Color("f06a50"), "eye": Color("2c2420")},
	"bottle": {"glass": Color("5fb58a"), "cork": Color("c9975c"), "paper": Color("fff3d0"), "tie": Color("d6473f")},
	"teapot": {"china": Color("f29ab0"), "trim": Color("fff6e0"), "knob": Color("f6bb2f")},
}
## How a catch turns on the line where it doesn't hang upright (radians about z): the fish by its nose.
const HANG_TURN := {"fish": 1.08}
## How far (m) under the pip's feet the float sits where the level draws no water, and how much of it is under the water's face.
const FLOAT_LOW := 0.2
const FLOAT_SUNK := 0.02
const HANG_SIZE := 1.35
const HANG_YAW := 0.17
## The catch comes out of the water with this many ticks of the reel left, and is all the way up with HANG_DONE left: HANG_HIGH
## (m) over the water, or HANG_UNDER under the rod's tip where the water is far down.
const HANG_FROM := 36
const HANG_DONE := 12
const HANG_HIGH := 0.36
const HANG_UNDER := 0.5
const LINE_WIDTH := 0.012

var _line: MeshInstance3D
var _float: MeshInstance3D
var _float_middle := Vector3.ZERO
var _up := 0.0
var _catch: Node3D
## The catch's middle and its highest point, where the line is tied, both from its own origin as it hangs.
var _middle := Vector3.ZERO
var _tie := Vector3.ZERO

## Catch `index` of Abilities.catches(), its middle at the origin, side on along x; not yet in the tree.
static func catch_model(index: int) -> Node3D:
	var id := str(Abilities.catches()[index].id)
	var holder := Node3D.new()
	holder.name = id
	Models.moving(CATCH_MODEL, id, CATCH_LOOKS[id], holder, false)
	return holder

## The line of a rod worn as `id` at `level`, whose float it takes.
func _init(id: String, level: int) -> void:
	_line = Primitives.mesh_node(Primitives.cached_box(Vector3(LINE_WIDTH, LINE_WIDTH, 1.0)), Primitives.shared_material(Color("fff6e0")), Vector3.ZERO, self)
	_float = AbilityBack.part(id, level, AbilityBack.FLOAT, self)
	_float_middle = _float.transform * _float.mesh.get_aabb().get_center()

## The line in the water at `spot` (this node's parent's space), catch `index` on it, `left` ticks of the reel to go.
func show_at(spot: Vector3, index: int, left: int) -> void:
	position = spot
	_float.visible = left > HANG_FROM
	if _float.visible: _float.position = Vector3.DOWN * FLOAT_SUNK - _float_middle
	else:
		if _catch == null: _hang(index)
		_up = smoothstep(0.0, 1.0, float(HANG_FROM - left) / float(HANG_FROM - HANG_DONE))

## Ties the line to the rod's `tip` (global), with the catch as high as the reel has it.
func tie(tip: Vector3) -> void:
	var from := to_local(tip)
	var end := Vector3.ZERO
	if not _float.visible and _catch != null:
		_catch.position = Vector3.UP * maxf(HANG_HIGH, from.y - HANG_UNDER) * _up - _middle
		end = _catch.position + _tie
	Primitives.stretch(_line, from, end)

func _hang(index: int) -> void:
	_catch = catch_model(index)
	_catch.rotation = Vector3(0.0, HANG_YAW, float(HANG_TURN.get(_catch.name, 0.0)))
	_catch.scale = Vector3.ONE * HANG_SIZE
	add_child(_catch)
	var drawn := _catch.get_child(0) as MeshInstance3D
	_middle = _catch.basis * Primitives.bounds(_catch).get_center()
	_tie = Vector3(0.0, -INF, 0.0)
	for vertex: Vector3 in drawn.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var placed := _catch.basis * (drawn.transform * vertex)
		if placed.y > _tie.y: _tie = placed
