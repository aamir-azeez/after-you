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

## A picture cut out of paper, standing upright and seen from both sides: `shapes` are [colour, outline (x right, y up, m)],
## each a hair in front of the last, and all of them together have a white cut edge `edge` wide. A shape whose third part
## is true is only printed on the others, with no edge of its own.
func cut_out(shapes: Array, z := 0.0, edge := 0.04) -> void:
	for shape: Array in shapes:
		if shape.size() > 2 and bool(shape[2]): continue
		for outline: PackedVector2Array in Geometry2D.offset_polygon(_round(shape[1]), edge, Geometry2D.JOIN_ROUND) if edge > 0.0 else [_round(shape[1])]:
			_upright(outline, z - 0.004, CUT, true)
	for index in range(shapes.size()): _upright(_round(shapes[index][1]), z + 0.0022 * float(index), shapes[index][0], false)

## Outlines run one way round, which offset_polygon and triangulate_polygon both need.
static func _round(outline: PackedVector2Array) -> PackedVector2Array:
	if not Geometry2D.is_polygon_clockwise(outline): return outline
	var turned := outline.duplicate()
	turned.reverse()
	return turned

func _upright(outline: PackedVector2Array, z: float, color: Color, both: bool) -> void:
	var corners := Geometry2D.triangulate_polygon(outline)
	for index in range(0, corners.size(), 3):
		var at: Array = [outline[corners[index]], outline[corners[index + 1]], outline[corners[index + 2]]]
		if (at[1] - at[0]).cross(at[2] - at[0]) > 0.0: at.reverse()
		for corner: Vector2 in at: _put(Vector3(corner.x, corner.y, z), Vector3.BACK, color)
		at.reverse()
		if both:
			for corner: Vector2 in at: _put(Vector3(corner.x, corner.y, z), Vector3.FORWARD, color)

## Outlines for cut_out.
static func oval(x: float, y: float, wide: float, tall: float, turn := 0.0, sides := 20) -> PackedVector2Array:
	var found := PackedVector2Array()
	for index in range(sides): found.append(Vector2(x, y) + (Vector2.from_angle(TAU * float(index) / float(sides)) * Vector2(wide, tall)).rotated(deg_to_rad(turn)))
	return found

## A box with soft corners of radius `soft`, from its low corner to its high one.
static func card(x0: float, y0: float, x1: float, y1: float, soft := 0.0) -> PackedVector2Array:
	var r := minf(soft, minf(absf(x1 - x0), absf(y1 - y0)) * 0.499)
	if r <= 0.0: return PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])
	var found := PackedVector2Array()
	for corner: Array in [[x1 - r, y1 - r, 0.0], [x0 + r, y1 - r, 90.0], [x0 + r, y0 + r, 180.0], [x1 - r, y0 + r, 270.0]]:
		for step in range(5): found.append(Vector2(corner[0], corner[1]) + Vector2.from_angle(deg_to_rad(float(corner[2]) + 22.5 * float(step))) * r)
	return found

static func points(flat: Array) -> PackedVector2Array:
	var found := PackedVector2Array()
	for index in range(0, flat.size(), 2): found.append(Vector2(flat[index], flat[index + 1]))
	return found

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
