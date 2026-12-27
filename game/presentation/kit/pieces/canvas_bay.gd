extends RefCounted
## World kit: a bay of tent canvas, the lift's "canvas" style (kit/pieces/lift.gd). The deck is striped in the street of
## tent's colours, the stripes running on down a wall of canvas at every edge, with a pole's tip through each corner; under it hangs the slack, a
## belly that pulls flat as the bay goes up. Every pad that lifts it is joined to it ("pulls", kit/new_pieces.gd): one on a
## floor under the bay by a rail along the floor to a tent pole that slides out of its sleeve at the floor's edge, one on a
## floor over it by a guy rope from a peg at that edge. Each bay of a stage has a colour of its own ("tint"), worn by its
## hem and by everything that pulls it, from the plug at the pad to the knob on the canvas. A pad further off than LINK_NEAR
## runs its line under the tents instead: down at its floor's edge, along below every bay and up into its own.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
## The stripes on top (soft, so either pip shows on them) and on the walls (the street's own orange and blue).
const TOP := [Color("f2a062"), Color("6c9ec4")]
const DRAPE := [Color("f0914a"), Color("4f86b5")]
const PANELS := 4
const TIP := Color("d9b27c")
const SLACK := Color("d9c6a2")
const PEG := Color("8b5b3a")
## One strong colour a bay, told apart from the canvas, the grass and the cheese.
const TINTS := [Color("d62239"), Color("6b2bb5"), Color("14753f"), Color("182a80")]
## How far the drape hangs in the middle of a side and at a corner (m), and the folds along a side.
const HANG := 0.34
const CORNER_HANG := 0.66
const FOLDS := 8
## How deep the slack hangs while the bay is down (m).
const BELLY := 0.42
const POLE_WIDTH := 0.06
const SLEEVE_LONG := 0.55
const ROPE_WIDTH := 0.038
## How far a pole or a rope reaches straight (m, along the ground), how far under the bay at rest a longer one runs, and how
## much lower each colour's lies, so no two share a line.
const LINK_NEAR := 1.6
const UNDER := 0.6
const APART := 0.13

var moving: Array[Node3D] = []
var _bottom := 0.0
var _top := 1.0
var _belly: Node3D
## [node, foot, the deck's point it holds (from the deck's middle), inner end's share: a pole or a rope from a fixed foot].
var _links: Array = []
var _center := Vector2.ZERO

static func build(rect: Rect2, bottom: float, top: float, deck: Node3D, parent: Node3D, pulls: Array, tint: int) -> RefCounted:
	var bay: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/canvas_bay.gd").new()
	bay._make(rect, bottom, top, deck, parent, pulls, TINTS[tint % TINTS.size()])
	return bay

func _make(rect: Rect2, bottom: float, top: float, deck: Node3D, parent: Node3D, pulls: Array, tint: Color) -> void:
	_bottom = bottom
	_top = top
	_center = rect.get_center()
	var half := rect.size / 2.0
	for index in range(2):
		Primitives.mesh_node(Primitives.cached_built("canvas_top %d %s" % [index, half], _top_mesh.bind(half, index)), _cloth(TOP[index]), Vector3.ZERO, deck)
		Primitives.mesh_node(Primitives.cached_built("canvas_drape %d %s" % [index, half], _drape_mesh.bind(half, index)), _cloth(DRAPE[index]), Vector3.ZERO, deck)
	for side: float in [-1.0, 1.0]:
		Parts.box(Vector3(half.x * 2.0 + 0.04, 0.04, 0.045), tint, Vector3(0, -0.018, side * half.y), deck)
		Parts.box(Vector3(0.045, 0.04, half.y * 2.0 + 0.04), tint, Vector3(side * half.x, -0.018, 0), deck)
		for end: float in [-1.0, 1.0]:
			Parts.box(Vector3(0.06, 0.24, 0.06), TIP, Vector3(end * half.x, 0.09, side * half.y), deck)
			Parts.ball(0.055, PEG, Vector3(end * half.x, 0.23, side * half.y), deck)
	_belly = Primitives.mesh_node(Primitives.cached_built("canvas_belly %s" % half, _belly_mesh.bind(half * 0.96)), _cloth(SLACK), Vector3(0, -0.03, 0), deck)
	moving.append(_belly)
	for pull: Dictionary in pulls: _link(pull, half, deck, parent, tint)

## `pull`: {"at": the pad, "foot": the edge of its floor nearest the bay}, both in the parent's space.
func _link(pull: Dictionary, half: Vector2, deck: Node3D, parent: Node3D, tint: Color) -> void:
	var at: Vector3 = pull.at
	var foot: Vector3 = pull.foot
	var over := foot.y > _top - 0.01
	var near := Vector2(clampf(foot.x - _center.x, -half.x, half.x), clampf(foot.z - _center.y, -half.y, half.y))
	var along := Vector3(foot.x - at.x, 0, foot.z - at.z)
	# A plug at the board's side, and along the floor from it to the floor's edge.
	var from := at + along.normalized() * 0.34
	Parts.box(Vector3(0.18, 0.11, 0.18), tint, Vector3(from.x, foot.y + 0.05, from.z), parent)
	if along.length() > 0.4:
		Primitives.bar_between(Vector3(from.x, foot.y + 0.035, from.z), Vector3(foot.x, foot.y + 0.035, foot.z), ROPE_WIDTH * 1.8, Primitives.shared_material(tint), parent)
	if over:
		# A peg leaning away from the pull, the rope through its eye.
		var away := (Vector3(foot.x - _center.x, 0, foot.z - _center.y)).normalized()
		Primitives.bar_between(foot - Vector3(0, 0.05, 0), foot + away * 0.07 + Vector3(0, 0.2, 0), 0.06, Primitives.shared_material(PEG), parent)
		foot += away * 0.05 + Vector3(0, 0.14, 0)
		var end := _run(foot, Vector3(near.x, 0.0, near.y), ROPE_WIDTH, tint, parent)
		_reach(end, Vector3(near.x, 0.0, near.y), ROPE_WIDTH, tint, parent)
		Parts.ball(0.11, tint, Vector3(near.x, 0.03, near.y), deck)
		return
	near *= 0.88
	var hold := Vector3(near.x, -0.05, near.y)
	var start := _run(foot, hold, POLE_WIDTH, tint, parent)
	_reach(start, hold, POLE_WIDTH, tint, parent)
	if start == foot: _reach(foot, hold, POLE_WIDTH * 1.6, PEG, parent, SLEEVE_LONG)
	Parts.ball(0.13, tint, foot, parent)
	# The pole's end comes through the canvas.
	Parts.ball(0.11, tint, Vector3(near.x, 0.02, near.y), deck)

## Where the part of a line that follows the bay starts: at `foot` when the deck's point `hold` is near, else under it,
## with the line's still bars from the foot down and along to there.
func _run(foot: Vector3, hold: Vector3, width: float, color: Color, parent: Node3D) -> Vector3:
	var under := Vector3(_center.x + hold.x, foot.y, _center.y + hold.z)
	if Vector2(under.x - foot.x, under.z - foot.z).length() <= LINK_NEAR: return foot
	under.y = minf(_bottom, foot.y) - UNDER - APART * float(maxi(0, TINTS.find(color)))
	var down := Vector3(foot.x, under.y, foot.z)
	var material := Primitives.shared_material(color)
	# Straight down, which bar_between cannot aim.
	Parts.box(Vector3(width, foot.y - down.y, width), color, (foot + down) / 2.0, parent)
	Primitives.bar_between(down, under, width, material, parent)
	Parts.ball(width, color, down, parent)
	Parts.ball(width, color, under, parent)
	return under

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

## Every other stripe of the top (`which` 0 or 1), across the bay.
static func _top_mesh(half: Vector2, which: int) -> ArrayMesh:
	var tool := _begin()
	for index in range(which, PANELS, 2):
		var x0 := -half.x + half.x * 2.0 * index / PANELS
		var x1 := x0 + half.x * 2.0 / PANELS
		_quad(tool, Vector3(x0, 0, -half.y), Vector3(x1, 0, -half.y), Vector3(x1, 0, half.y), Vector3(x0, 0, half.y), Vector3.UP)
	return tool.commit()

## The walls of stripe `which`: all round, each in the colour of the stripe over it, in folds, longest at the corners.
static func _drape_mesh(half: Vector2, which: int) -> ArrayMesh:
	var tool := _begin()
	for side in range(4):
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		var wide := half.x if side % 2 == 0 else half.y
		var out := half.y if side % 2 == 0 else half.x
		for index in range(FOLDS):
			var corners: Array[Vector3] = []
			for step: int in [index, index + 1]:
				var u := step * 2.0 / FOLDS - 1.0
				var drop := lerpf(HANG, CORNER_HANG, pow(absf(u), 3.0)) - (0.07 if step % 2 == 1 else 0.0)
				var flare := 0.085 if step % 2 == 1 else 0.02
				corners.append(turn * Vector3(u * wide, -0.01, out))
				corners.append(turn * Vector3(u * (wide + flare), -drop, out + flare))
			var across := clampf(((corners[0].x + corners[2].x) * 0.5 + half.x) / (half.x * 2.0), 0.0, 0.999)
			if int(across * PANELS) % 2 != which: continue
			var normal := (corners[1] - corners[0]).cross(corners[2] - corners[0]).normalized()
			_quad(tool, corners[0], corners[2], corners[3], corners[1], normal)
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
