extends RefCounted
## World kit: dug earth, laid over any flat brown top (kit/props.gd "bank" with "earth": true): broken rows of low furrows, a few
## clods and specks of lighter and darker soil. One mesh, coloured by its corners like all plain scenery, so it is drawn in the same batch as the
## rest and has no picture. The same place always gets the same earth. All of it stays under LOW, so whoever walks there is not in it.
const Primitives = preload("res://presentation/kit/primitives.gd")
## The furrows (m): from one to the next, how wide and how high, and how long a stretch of one is.
const ROW := 0.27
const RIDGE := 0.15
const LOW := 0.016
const STRETCH := Vector2(0.55, 1.5)
## Clods and specks to a square metre.
const CLODS := 3.2
const SPECKS := 7.0
## This much of the edge stays clear.
const EDGE := 0.07

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _rng := RandomNumberGenerator.new()

## Lays it over a top of `size` (x, z m) whose middle is `at` in `parent`'s space, coloured from `top`.
static func lay(parent: Node3D, size: Vector2, at: Vector3, top: Color) -> MeshInstance3D:
	var made := new()
	made._rng.seed = hash([roundi(size.x * 100.0), roundi(size.y * 100.0)])
	made._furrows(size * 0.5 - Vector2.ONE * EDGE, top)
	made._crumbs(size * 0.5 - Vector2.ONE * EDGE * 1.6, top, size.x * size.y)
	return Primitives.mesh_node(made._mesh(), Primitives.palette_material(Primitives.shared_material(top)), at, parent)

func _furrows(half: Vector2, top: Color) -> void:
	var rows := int(half.y * 2.0 / ROW)
	for row: int in rows:
		var z := (float(row) - float(rows - 1) * 0.5) * ROW
		var x := -half.x + _rng.randf() * 0.35
		while x < half.x - 0.2:
			var to := minf(x + _rng.randf_range(STRETCH.x, STRETCH.y), half.x)
			var off := _rng.randf_range(-0.025, 0.025)
			_ridge(Vector3(x, 0.0, z + off), Vector3(to, 0.0, z - off), top.lightened(_rng.randf_range(0.03, 0.08)), top.darkened(_rng.randf_range(0.08, 0.14)))
			x = to + _rng.randf_range(0.08, 0.3)

## A long low roof from `a` to `b`, running out to a point at both ends: its sunny side and its shaded one.
func _ridge(a: Vector3, b: Vector3, bright: Color, dark: Color) -> void:
	var in_a := a.lerp(b, 0.12) + Vector3(0, LOW * 0.85, 0)
	var in_b := a.lerp(b, 0.88) + Vector3(0, LOW * 0.85, 0)
	for side: float in [-1.0, 1.0]:
		var out := Vector3(0, 0, side * RIDGE * 0.5)
		var foot_a := a.lerp(b, 0.12) + out
		var foot_b := a.lerp(b, 0.88) + out
		var tone := bright if side < 0.0 else dark
		_face(a, in_a, foot_a, tone)
		_face(foot_a, in_a, in_b, tone)
		_face(foot_a, in_b, foot_b, tone)
		_face(foot_b, in_b, b, tone)

func _crumbs(half: Vector2, top: Color, area: float) -> void:
	for clod: int in roundi(area * CLODS):
		var at := Vector3(_rng.randf_range(-half.x, half.x), 0.0, _rng.randf_range(-half.y, half.y))
		var wide := _rng.randf_range(0.022, 0.05)
		var tone := top.lightened(_rng.randf_range(0.04, 0.14)) if _rng.randf() < 0.6 else top.darkened(0.12)
		var peak := at + Vector3(wide * 0.2, LOW, 0.0)
		var turn := _rng.randf() * TAU
		for corner: int in 5: _face(at + _round(turn, corner, wide), peak, at + _round(turn, corner + 1, wide), tone)
	for speck: int in roundi(area * SPECKS):
		var at := Vector3(_rng.randf_range(-half.x, half.x), LOW * 0.95, _rng.randf_range(-half.y, half.y))
		var wide := _rng.randf_range(0.008, 0.017)
		var tone := top.lightened(0.3) if _rng.randf() < 0.45 else top.darkened(0.28)
		var turn := _rng.randf() * TAU
		for corner: int in [1, 3]: _face(at + _round(turn, 0, wide), at + _round(turn, corner, wide), at + _round(turn, corner + 1, wide), tone)

static func _round(turn: float, corner: int, wide: float) -> Vector3:
	return Vector3(cos(turn + TAU * corner / 5.0), 0.0, sin(turn + TAU * corner / 5.0)) * wide

## One triangle, whichever way round its corners come, seen from above.
func _face(a: Vector3, b: Vector3, c: Vector3, tone: Color) -> void:
	var up := (c - a).cross(b - a)
	if up.length_squared() < 1e-12: return
	if up.y < 0.0:
		_face(a, c, b, tone)
		return
	for point: Vector3 in [a, b, c]:
		_points.append(point)
		_normals.append(up.normalized())
		_colors.append(tone)

func _mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made
