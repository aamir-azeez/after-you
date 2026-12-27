extends Node3D
## The Fishing rod while a cast is out: the rod held toward the water, its line, the float, and then what is on the line
## rising out of it. Drawn from the rules' cast alone (runtime.gd ability_view), so live play, a friend's replay and the memory
## show the same catch. Also the catches' models: one file, a part for each id in content/fishing_catches.json
## (tools/blender/models/fishing_catches.py), read the first time a catch is drawn and kept until SessionRelease (kit/models.gd).
const Abilities = preload("res://core/physical/abilities.gd")
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")

const CATCH_MODEL := "res://assets/models/fishing_catches.glb"
const CATCH_LOOKS := {
	"old_boot": {"leather": Color("8a5a3c"), "sole": Color("5a3b28"), "patch": Color("d8b07a")},
	"tin_can": {"tin": Color("b9c3c9"), "label": Color("d6473f"), "rim": Color("8a949c")},
	"starfish": {"star": Color("f58a3c"), "dot": Color("ffd9a0")},
	"fish": {"skin": Color("4fa8dc"), "belly": Color("dcefff"), "fin": Color("f6bb2f"), "eye": Color("2c2420")},
	"rubber_duck": {"body": Color("ffd23f"), "beak": Color("f5862e"), "eye": Color("2c2420")},
	"crab": {"shell": Color("e8504a"), "claw": Color("f06a50"), "white": Color("fff6e0"), "eye": Color("2c2420")},
	"bottle": {"glass": Color("5fb58a"), "cork": Color("c9975c"), "paper": Color("fff3d0"), "tie": Color("d6473f")},
	"teapot": {"china": Color("f29ab0"), "trim": Color("fff6e0"), "knob": Color("f6bb2f")},
}
## How a catch turns on the line where it doesn't hang upright (radians about z): the fish by its nose.
const HANG_TURN := {"fish": 1.08}
## How high (cm) the float sits: about the water's face.
const FLOAT_CM := -20
const HANG_SIZE := 1.35
const HANG_YAW := 0.17
## The catch comes out of the water with this many ticks of the reel left, and is all the way up HANG_HIGH (m) with HANG_DONE left.
const HANG_FROM := 36
const HANG_DONE := 12
const HANG_HIGH := 0.36
## The rod from the pip's feet: out toward the water, up, and a little to the side (m).
const GRIP := Vector3(0.22, 0.32, 0.32)
const ROD: Array[Vector3] = [Vector3(0.0, -0.1, -0.1), Vector3.ZERO, Vector3(0.0, 0.36, 0.32), Vector3(0.0, 0.53, 0.66)]
const ROD_WIDTH := 0.036
const LINE_WIDTH := 0.012

var _rod := Node3D.new()
var _line: MeshInstance3D
var _float := Node3D.new()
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

func _init() -> void:
	add_child(_rod)
	var wood := Primitives.shared_material(Color("9a6a3c"))
	for i in range(ROD.size() - 1): Primitives.bar_between(ROD[i], ROD[i + 1], ROD_WIDTH, wood, _rod)
	Primitives.mesh_node(Primitives.sphere_mesh(0.055), Primitives.shared_material(Color("f2b632")), Vector3(0.0, 0.02, 0.07), _rod)
	_line = Primitives.mesh_node(Primitives.cached_box(Vector3(LINE_WIDTH, LINE_WIDTH, 1.0)), Primitives.shared_material(Color("fff6e0")), Vector3.ZERO, self)
	add_child(_float)
	Primitives.mesh_node(Primitives.sphere_mesh(0.055), Primitives.shared_material(Color("e5584a")), Vector3(0.0, 0.07, 0.0), _float)
	Primitives.mesh_node(Primitives.sphere_mesh(0.05), Primitives.shared_material(Color("fff3e2")), Vector3(0.0, 0.02, 0.0), _float)

## The pip's feet at `feet` and the line in the water at `spot` (this node's parent's space), catch `index` on it,
## `left` ticks of the reel to go.
func show_at(feet: Vector3, spot: Vector3, index: int, left: int) -> void:
	var toward := Vector3(spot.x - feet.x, 0.0, spot.z - feet.z).normalized()
	var turned := Basis(Vector3.UP, atan2(toward.x, toward.z))
	_rod.transform = Transform3D(turned, feet + turned * GRIP)
	var end := spot + Vector3.UP * 0.05
	_float.position = spot
	_float.visible = left > HANG_FROM
	if not _float.visible:
		if _catch == null: _hang(index)
		var up := smoothstep(0.0, 1.0, float(HANG_FROM - left) / float(HANG_FROM - HANG_DONE))
		_catch.position = spot + Vector3.UP * HANG_HIGH * up - _middle
		end = _catch.position + _tie
	var tip := _rod.transform * ROD[ROD.size() - 1]
	_line.transform = Transform3D(Basis.looking_at(end - tip, Vector3.FORWARD) * Basis.from_scale(Vector3(1.0, 1.0, tip.distance_to(end))), (tip + end) * 0.5)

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
