extends RefCounted
## World kit: a bay of tent canvas, the lift's "canvas" style (kit/pieces/lift.gd). The deck is striped canvas with a
## scalloped edge; under it hangs the slack, a belly that pulls flat as the bay goes up. Every pad that lifts it is joined to it
## ("pulls", kit/new_pieces.gd): one on a floor under the bay by a rail along the floor to a tent pole that slides out of its
## sleeve at the floor's edge, one on a floor over it by a guy rope from a peg at that edge.
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
## The stripes on top (pale, so either pip shows on them), the scallops, the cord round the edge.
const TOP := [Color("f4e7cb"), Color("8fb4d3")]
const EDGE := [Color("e8803c"), Color("3f6ea3")]
const CORD := Color("fbf3e0")
const SLACK := Color("d9c6a2")
const POLE := Color("e2b877")
const SLEEVE := Color("8b5b3a")
const GUY := Color("cf4538")
const STRIPE := 0.3
const SCALLOP := 0.26
## How deep the slack hangs while the bay is down (m).
const BELLY := 0.42
const POLE_WIDTH := 0.05
const SLEEVE_LONG := 0.55
const ROPE_WIDTH := 0.022

var moving: Array[Node3D] = []
var _bottom := 0.0
var _top := 1.0
var _belly: Node3D
## [node, foot, the deck's point it holds (from the deck's middle), inner end's share: a pole or a rope from a fixed foot].
var _links: Array = []
var _center := Vector2.ZERO

static func build(rect: Rect2, bottom: float, top: float, deck: Node3D, parent: Node3D, pulls: Array) -> RefCounted:
	var bay: RefCounted = load("res://presentation/kit/pieces/canvas_bay.gd").new()
	bay._make(rect, bottom, top, deck, parent, pulls)
	return bay

func _make(rect: Rect2, bottom: float, top: float, deck: Node3D, parent: Node3D, pulls: Array) -> void:
	_bottom = bottom
	_top = top
	_center = rect.get_center()
	var half := rect.size / 2.0
	for index in range(2):
		Primitives.mesh_node(Primitives.cached_built("canvas_top %d %s" % [index, half], _top_mesh.bind(half, index)), _cloth(TOP[index]), Vector3.ZERO, deck)
		Primitives.mesh_node(Primitives.cached_built("canvas_edge %d %s" % [index, half], _edge_mesh.bind(half, index)), _cloth(EDGE[index]), Vector3.ZERO, deck)
	for side: float in [-1.0, 1.0]:
		Parts.box(Vector3(half.x * 2.0 + 0.03, 0.035, 0.035), CORD, Vector3(0, -0.012, side * half.y), deck)
		Parts.box(Vector3(0.035, 0.035, half.y * 2.0 + 0.03), CORD, Vector3(side * half.x, -0.012, 0), deck)
	_belly = Primitives.mesh_node(Primitives.cached_built("canvas_belly %s" % half, _belly_mesh.bind(half * 0.96)), _cloth(SLACK), Vector3(0, -0.03, 0), deck)
	moving.append(_belly)
	for pull: Dictionary in pulls: _link(pull, half, parent)

## `pull`: {"at": the pad, "foot": the edge of its floor nearest the bay}, both in the parent's space.
func _link(pull: Dictionary, half: Vector2, parent: Node3D) -> void:
	var at: Vector3 = pull.at
	var foot: Vector3 = pull.foot
	var over := foot.y > _top - 0.01
	var near := Vector2(clampf(foot.x - _center.x, -half.x, half.x), clampf(foot.z - _center.y, -half.y, half.y))
	var color := GUY if over else SLEEVE
	var along := Vector3(foot.x - at.x, 0, foot.z - at.z)
	# Along the floor, from the board's edge to the floor's.
	if along.length() > 0.4:
		var from := at + along.normalized() * 0.34
		Primitives.bar_between(Vector3(from.x, foot.y + 0.012, from.z), Vector3(foot.x, foot.y + 0.012, foot.z), ROPE_WIDTH * 2.0 if over else 0.07, Primitives.shared_material(color), parent)
	if over:
		# A peg leaning away from the pull, the rope through its eye.
		var away := (Vector3(foot.x - _center.x, 0, foot.z - _center.y)).normalized()
		Primitives.bar_between(foot - Vector3(0, 0.05, 0), foot + away * 0.07 + Vector3(0, 0.2, 0), 0.05, Primitives.shared_material(POLE), parent)
		foot += away * 0.05 + Vector3(0, 0.14, 0)
		_reach(foot, Vector3(near.x, 0.0, near.y), ROPE_WIDTH, GUY, parent)
		return
	near *= 0.88
	var hold := Vector3(near.x, -0.05, near.y)
	_reach(foot, hold, POLE_WIDTH, POLE, parent)
	_reach(foot, hold, POLE_WIDTH * 1.5, SLEEVE, parent, SLEEVE_LONG)
	Parts.ball(0.1, EDGE[0], foot, parent)

func _reach(foot: Vector3, hold: Vector3, width: float, color: Color, parent: Node3D, long: float = 0.0) -> void:
	var node := Node3D.new()
	node.name = "CanvasLink"
	parent.add_child(node)
	Primitives.mesh_node(Primitives.shared_mesh("cylinder", width, 1.0), Primitives.shared_material(color), Vector3(0, 0.5, 0), node)
	_links.append([node, foot, hold, long])
	moving.append(node)

## Shows the bay at `height`: the slack drawn in, every pole and rope from its foot to the deck.
func place(height: float) -> void:
	var up := clampf((height - _bottom) / maxf(_top - _bottom, 0.01), 0.0, 1.0)
	_belly.scale.y = lerpf(1.0, 0.12, up)
	for link: Array in _links:
		var to: Vector3 = Vector3(_center.x, height, _center.y) + link[2]
		var way: Vector3 = to - link[1]
		var long := maxf(way.length(), 0.05)
		var y := way / long
		var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		link[0].transform = Transform3D(Basis(x, y * (link[3] if link[3] > 0.0 else long), x.cross(y)), link[1])

static func _cloth(color: Color) -> StandardMaterial3D:
	return Primitives.shared_material(color, 0.95)

static func _strips(size: float) -> int: return maxi(2, roundi(size * 2.0 / STRIPE))

## Every other stripe of the top (`which` 0 or 1), across the bay.
static func _top_mesh(half: Vector2, which: int) -> ArrayMesh:
	var tool := _begin()
	var count := _strips(half.x)
	for index in range(which, count, 2):
		var x0 := -half.x + half.x * 2.0 * index / count
		var x1 := -half.x + half.x * 2.0 * (index + 1) / count
		_quad(tool, Vector3(x0, 0, -half.y), Vector3(x1, 0, -half.y), Vector3(x1, 0, half.y), Vector3(x0, 0, half.y), Vector3.UP)
	return tool.commit()

## Every other scallop of the edge, all round, each a strip that ends in a half round.
static func _edge_mesh(half: Vector2, which: int) -> ArrayMesh:
	var tool := _begin()
	for side in range(4):
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		var wide := half.x if side % 2 == 0 else half.y
		var out := half.y if side % 2 == 0 else half.x
		var count := _strips(wide)
		for index in range((which + side) % 2, count, 2):
			var x0 := -wide + wide * 2.0 * index / count
			var x1 := -wide + wide * 2.0 * (index + 1) / count
			var flare := 0.03
			var drop := SCALLOP * 0.55
			var normal := turn * Vector3(0, 0.15, 1).normalized()
			_quad(tool, turn * Vector3(x0, -0.01, out), turn * Vector3(x1, -0.01, out), turn * Vector3(x1, -drop, out + flare), turn * Vector3(x0, -drop, out + flare), normal)
			var middle := Vector3((x0 + x1) * 0.5, -drop, out + flare)
			var last := Vector3(x1, -drop, out + flare)
			for step in range(1, 7):
				var angle := PI * step / 6.0
				var next := Vector3(middle.x + cos(angle) * (x1 - x0) * 0.5, -drop - sin(angle) * (SCALLOP - drop), out + flare)
				for corner: Vector3 in [middle, last, next]:
					tool.set_normal(normal)
					tool.add_vertex(turn * corner)
				last = next
	return tool.commit()

## The slack under the canvas: a shallow bag, deepest in the middle, in soft folds.
static func _belly_mesh(half: Vector2) -> ArrayMesh:
	var tool := _begin()
	var points: Array = []
	for row in range(7):
		for column in range(7):
			var u := column / 3.0 - 1.0
			var v := row / 3.0 - 1.0
			var deep := (1.0 - u * u) * (1.0 - v * v)
			points.append(Vector3(u * half.x, -BELLY * deep * (1.0 + 0.16 * (column % 2) - 0.12 * (row % 2)) - 0.02, v * half.y))
	for row in range(6):
		for column in range(6):
			var a: Vector3 = points[row * 7 + column]
			var b: Vector3 = points[row * 7 + column + 1]
			var c: Vector3 = points[row * 7 + column + 8]
			var d: Vector3 = points[row * 7 + column + 7]
			_quad(tool, a, d, c, b, (d - a).cross(b - a).normalized() * -1.0)
	return tool.commit()

static func _begin() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool

static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	for corner: Vector3 in [a, b, c, a, c, d]:
		tool.set_normal(normal)
		tool.add_vertex(corner)
