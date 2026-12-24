extends RefCounted
## Printed paper as one mesh and one draw call: boxes and flat prints of any colour, for a book's pages and covers
## (kit/book_pile.gd) and the paper that pops up from them (kit/pieces/pop_up.gd).
const Primitives = preload("res://presentation/kit/primitives.gd")
const CUT := Color("fffaf0")

var _tool := SurfaceTool.new()

func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

## A flat print at height `y` over the floor: `points` (x, z), a convex shape.
func flat(points: PackedVector2Array, y: float, color: Color) -> void:
	var turned := 0.0
	for index in range(points.size()): turned += points[index].cross(points[(index + 1) % points.size()])
	var corners := points.duplicate()
	if turned > 0.0: corners.reverse()
	for index in range(1, corners.size() - 1):
		for corner: Vector2 in [corners[0], corners[index + 1], corners[index]]: _put(Vector3(corner.x, y, corner.y), Vector3.UP, color)

func rect(at: Rect2, y: float, color: Color) -> void:
	flat(PackedVector2Array([at.position, Vector2(at.end.x, at.position.y), at.end, Vector2(at.position.x, at.end.y)]), y, color)

func round_spot(middle: Vector2, radius: float, y: float, color: Color, sides: int = 12) -> void:
	flat(PackedVector2Array(range(sides).map(func(index: int) -> Vector2: return middle + Vector2.from_angle(TAU * float(index) / float(sides)) * radius)), y, color)

## A box from `low` to `high`, its top in `top` and its sides in `side`; no underside.
func box(low: Vector3, high: Vector3, top: Color, side: Color) -> void:
	rect(Rect2(low.x, low.z, high.x - low.x, high.z - low.z), high.y, top)
	wall(Vector2(low.x, high.z), Vector2(high.x, high.z), low.y, high.y, side)
	wall(Vector2(high.x, high.z), Vector2(high.x, low.z), low.y, high.y, side)
	wall(Vector2(high.x, low.z), Vector2(low.x, low.z), low.y, high.y, side)
	wall(Vector2(low.x, low.z), Vector2(low.x, high.z), low.y, high.y, side)

## An upright face over the line `from` to `to` (x, z), seen from its right-hand side as it runs.
func wall(from: Vector2, to: Vector2, foot: float, head: float, color: Color) -> void:
	var along := (to - from).normalized()
	var out := Vector3(-along.y, 0, along.x)
	var a := Vector3(from.x, head, from.y)
	var b := Vector3(to.x, head, to.y)
	var c := Vector3(to.x, foot, to.y)
	var d := Vector3(from.x, foot, from.y)
	for corner: Vector3 in [a, b, c, a, c, d]: _put(corner, out, color)

## A flat band through `points`, `wide` across, seen from both sides, with a stitch down each edge.
func band(points: Array, wide: float, color: Color, stitch: Color) -> void:
	var across := Vector3.RIGHT
	for index in range(points.size() - 1):
		var from: Vector3 = points[index]
		var to: Vector3 = points[index + 1]
		var way := (to - from).normalized()
		if absf(way.y) < 0.98: across = way.cross(Vector3.UP).normalized()
		var up := across.cross(way).normalized()
		_strip(from, to, across * wide * 0.5, up, 0.0, color)
		_strip(from, to, across * wide * 0.5, -up, 0.0, color)
		for side: float in [-1.0, 1.0]:
			for face: Vector3 in [up, -up]: _strip(from + across * side * wide * 0.38, to + across * side * wide * 0.38, across * 0.006, face, 0.003, stitch)

func _strip(from: Vector3, to: Vector3, half: Vector3, face: Vector3, out: float, color: Color) -> void:
	var corners: Array = [from - half, from + half, to + half, to - half]
	if (corners[2] - corners[0]).cross(corners[1] - corners[0]).dot(face) < 0.0: corners.reverse()
	for corner: int in [0, 1, 2, 0, 2, 3]: _put(corners[corner] + face * out, face, color)

func _put(at: Vector3, normal: Vector3, color: Color) -> void:
	_tool.set_color(color)
	_tool.set_normal(normal)
	_tool.add_vertex(at)

## The mesh under `parent`, folded with the scenery like any other still thing.
func done(parent: Node3D, name: String) -> MeshInstance3D:
	_tool.index()
	var node := MeshInstance3D.new()
	node.name = name
	node.mesh = _tool.commit()
	node.material_override = Primitives.palette_material(Primitives.shared_material(Color.WHITE))
	parent.add_child(node)
	return node
