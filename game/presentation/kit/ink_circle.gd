extends RefCounted
## The stamp keeper's ink: what a stamp leaves, and the footprints of whoever
## carried it. Never on its own: a print goes with a trail or a stamping a
## player sees. Dressing data rows:
##   {"kind": "ink_circle", "at": [x, z], "y": cm, "radius": cm, "tilt": degrees,
##    "rot": degrees, "variant": n, "print": "circle"|"picture"|"crab"|"splat"}
##   {"kind": "ink_steps", "points": [[x, z], [x, z], ...], "y": cm,
##    "stands": [[point, x, z], ...]}
## (a row with "at" and no points is a short walk on from there)
## "print" is what landed: "circle" the round handle, the only print the keeper
## leaves before Fog Marsh; "picture" the carved face, once he has turned it
## round; "crab" the crab's own stamp, in the Tide only; "splat" spilt ink.
## "tilt" stands a print up: 0 lies flat facing up, 90 faces +z (a front face);
## "rot" turns it about the up axis afterwards. "variant" shifts where the print
## is heavy and where it misses. Sit it a hair proud of the face it is stamped
## on; splat_on() lays a splat on a rounded one. Steps follow the points in
## turn, in one mesh. At a point named in "stands" (its index, then the spot on
## the floor below his mark) he stopped to stamp: both feet side by side, facing
## the mark, and the walk goes on from there.

const Primitives = preload("res://presentation/kit/primitives.gd")
const INK := Color("c0392f")
const PRINTS := ["circle", "picture", "crab", "splat"]
const STEPS := 40
## The print's line, as a share of its radius, before the uneven pressure.
const LINE := 0.2
const DEFAULT_RADIUS_CM := 6.0
## Wet ink: a little shine.
const WET := 0.3
## One footprint, half its width and half its length, how far apart along the walk
## and how far either side of it (metres): the keeper's own feet, kit/keeper_figure.gd.
const FOOT := Vector2(0.027, 0.041)
const STRIDE := 0.12
const FOOT_APART := 0.042
## Toes turned a little out (radians).
const TOE_OUT := 0.2
const FOOT_CORNERS := 10
## A splat: points round its edge, and the drops thrown clear of it.
const SPLAT_CORNERS := 26
const SPLAT_DROPS := 4
const DROP_CORNERS := 7
## How far a splat laid on a rounded thing stands off it (metres).
const PROUD := 0.004
## Metres a steps row with no points walks.
const SHORT_WALK := 0.4

static func radius_of(spec: Dictionary) -> float:
	return float(spec.get("radius", DEFAULT_RADIUS_CM)) / 100.0 * float(spec.get("size", 1.0))

static func build(root: Node3D, spec: Dictionary) -> MeshInstance3D:
	var radius := radius_of(spec)
	var variant := int(spec.get("variant", 0))
	var shape: ArrayMesh
	match str(spec.get("print", "circle")):
		"picture": shape = picture_mesh(radius)
		"crab": shape = crab_mesh(radius, variant)
		"splat": shape = splat_mesh(radius, variant)
		_: shape = mesh(radius, variant)
	var mark := _ink(shape, spec, root)
	mark.rotation.x = deg_to_rad(float(spec.get("tilt", 0.0)))
	return mark

## The points of a steps row in floor metres.
static func points(spec: Dictionary) -> PackedVector2Array:
	var found := PackedVector2Array()
	for point: Array in spec.get("points", []): found.append(Vector2(float(point[0]), float(point[1])) / 100.0)
	if found.size() < 2:
		var at: Array = spec.get("at", [0, 0])
		var from := Vector2(float(at[0]), float(at[1])) / 100.0
		found = PackedVector2Array([from, from + Vector2(0.0, SHORT_WALK)])
	return found

## The footprints, alternating left and right, along the row's points, which are
## floor coordinates: root stands at the floor's origin, or at "at" if given.
static func build_steps(root: Node3D, spec: Dictionary) -> MeshInstance3D:
	var mark := _ink(steps_mesh(points(spec), spec.get("stands", [])), spec, root)
	mark.position = -Vector3(root.position.x, 0.0, root.position.z)
	return mark

static func steps_mesh(path: PackedVector2Array, stands: Array = []) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var faces := {}
	for stand: Array in stands: faces[int(stand[0])] = Vector2(float(stand[1]), float(stand[2])) / 100.0
	# Metres walked to the next print, carried round each corner.
	var next := STRIDE * 0.5
	var walked := 0.0
	var step := 0
	for leg in range(path.size()):
		if faces.has(leg):
			var facing: Vector2 = (faces[leg] - path[leg]).normalized()
			for side: float in [-1.0, 1.0]: _foot(vertices, indices, path[leg], facing, side)
			next = walked + STRIDE
		if leg == path.size() - 1: break
		var span := path[leg + 1] - path[leg]
		var length := span.length()
		if length <= 0.0: continue
		# The last step before he stands is the stand itself.
		var last := walked + length - (STRIDE * 0.6 if faces.has(leg + 1) else 0.0)
		while next <= last:
			_foot(vertices, indices, path[leg] + span / length * (next - walked), span / length, 1.0 if step % 2 == 0 else -1.0)
			step += 1
			next += STRIDE
		walked += length
	return _flat(vertices, indices)

## One print, `side` 1 the right foot, -1 the left, of whoever faces `ahead` at `at`: an egg, its wide end the toes.
static func _foot(vertices: PackedVector3Array, indices: PackedInt32Array, at: Vector2, ahead: Vector2, side: float) -> void:
	at += Vector2(-ahead.y, ahead.x) * FOOT_APART * side
	var toe := ahead.rotated(TOE_OUT * side)
	var across := Vector2(-toe.y, toe.x)
	var base := vertices.size()
	for corner in range(FOOT_CORNERS):
		var angle := TAU * float(corner) / float(FOOT_CORNERS)
		var out := at + toe * (cos(angle) * FOOT.y) + across * (sin(angle) * FOOT.x * (1.0 + 0.32 * cos(angle)))
		vertices.append(Vector3(out.x, 0.0, out.y))
	_fan(indices, base, FOOT_CORNERS)

static func _ink(shape: Mesh, spec: Dictionary, root: Node3D) -> MeshInstance3D:
	var mark := Primitives.mesh_node(shape, Primitives.shared_material(Color(spec.get("color", INK)), WET), Vector3.ZERO, root)
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mark

## The carved picture, printed: a frame line and a star.
static func picture_mesh(radius: float) -> ArrayMesh:
	var vertices := PackedVector3Array([Vector3.ZERO])
	var indices := PackedInt32Array()
	for step in range(10):
		var angle := TAU * float(step) / 10.0
		var r := radius * (0.62 if step % 2 == 0 else 0.3)
		vertices.append(Vector3(sin(angle) * r, 0.0, -cos(angle) * r))
	for step in range(10): indices.append_array(PackedInt32Array([0, 1 + step, 1 + (step + 1) % 10]))
	_ring(vertices, indices, radius, radius * LINE * 0.6, 0.0, -1)
	return _flat(vertices, indices)

## The crab's stamp: the ring with a little crab in it, two claws up.
static func crab_mesh(radius: float, variant: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	# Shell, an oval.
	for corner in range(8):
		var angle := TAU * float(corner) / 8.0
		vertices.append(Vector3(cos(angle) * 0.34, 0.0, 0.08 + sin(angle) * 0.22) * radius)
	_fan(indices, 0, 8)
	for side: float in [-1.0, 1.0]:
		# A claw: a notched blob up and out from the shell, on a short arm.
		_triangle(vertices, indices, radius, Vector2(0.22 * side, -0.05), Vector2(0.38 * side, -0.3), Vector2(0.32 * side, 0.02))
		_triangle(vertices, indices, radius, Vector2(0.3 * side, -0.26), Vector2(0.27 * side, -0.56), Vector2(0.44 * side, -0.33))
		_triangle(vertices, indices, radius, Vector2(0.3 * side, -0.26), Vector2(0.56 * side, -0.5), Vector2(0.46 * side, -0.24))
		# Three legs.
		for leg in range(3):
			var z := 0.02 + 0.13 * float(leg)
			_triangle(vertices, indices, radius, Vector2(0.26 * side, z), Vector2(0.62 * side, z + 0.06 + 0.04 * float(leg)), Vector2(0.26 * side, z + 0.1))
	_ring(vertices, indices, radius, radius * LINE * 0.7, float(variant) * 2.4, posmod(7 + variant * 11, STEPS))
	return _flat(vertices, indices)

## Spilt ink: a blot with uneven fingers and a few drops flung clear of it, all inside twice `radius`.
static func splat_mesh(radius: float, variant: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var turn := float(variant) * 1.9
	for corner in range(SPLAT_CORNERS):
		var angle := TAU * float(corner) / float(SPLAT_CORNERS)
		var finger := maxf(0.0, sin(angle * 5.0 + turn)) * (0.6 + 0.4 * sin(angle * 2.0 + turn * 1.7))
		var r := radius * (0.72 + 0.1 * sin(angle * 3.0 + turn * 2.3) + 0.34 * finger)
		vertices.append(Vector3(cos(angle) * r, 0.0, sin(angle) * r))
	_fan(indices, 0, SPLAT_CORNERS)
	for drop in range(SPLAT_DROPS):
		var way := turn + TAU * (float(drop) + 0.35 * sin(turn + float(drop) * 2.1)) / float(SPLAT_DROPS)
		var middle := Vector3(cos(way), 0.0, sin(way)) * radius * (1.3 + 0.35 * absf(sin(turn * 3.0 + float(drop))))
		var size := radius * (0.1 + 0.09 * absf(sin(turn + float(drop) * 1.3)))
		var base := vertices.size()
		for corner in range(DROP_CORNERS):
			var angle := TAU * float(corner) / float(DROP_CORNERS)
			vertices.append(middle + Vector3(cos(angle), 0.0, sin(angle)) * size)
		_fan(indices, base, DROP_CORNERS)
	return _flat(vertices, indices)

## A splat that landed on a rounded thing: the blot laid point by point on `on`'s own surface where the line from `from`
## along `toward` (both in its space) meets it, and carried by it from then on. Null where nothing is hit.
static func splat_on(on: MeshInstance3D, from: Vector3, toward: Vector3, radius: float, variant: int) -> MeshInstance3D:
	var surface := on.mesh.generate_triangle_mesh()
	var way := toward.normalized()
	if surface == null or surface.intersect_ray(from, way).is_empty(): return null
	var flat := splat_mesh(radius, variant).surface_get_arrays(0)
	var points_: PackedVector3Array = flat[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = flat[Mesh.ARRAY_INDEX]
	var turned := Basis(Quaternion(Vector3.UP, -way))
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var landed: Array[bool] = []
	for point: Vector3 in points_:
		var hit: Dictionary = surface.intersect_ray(from + turned * point, way)
		landed.append(not hit.is_empty())
		var normal: Vector3 = Vector3.ZERO if hit.is_empty() else (hit.normal as Vector3).normalized()
		if normal.dot(way) > 0.0: normal = -normal
		vertices.append(from + turned * point if hit.is_empty() else (hit.position as Vector3) + normal * PROUD)
		normals.append(-way if hit.is_empty() else normal)
	# What missed it (over its edge) is left out.
	var kept := PackedInt32Array()
	for at in range(0, indices.size(), 3):
		if landed[indices[at]] and landed[indices[at + 1]] and landed[indices[at + 2]]: kept.append_array(indices.slice(at, at + 3))
	return _ink(_shape(vertices, normals, kept), {}, on)

## A flat ring in the xz plane, facing up: a heavier side, a lighter side and
## one small gap, as a rubbed rubber edge leaves it.
static func mesh(radius: float, variant: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	_ring(vertices, indices, radius, radius * LINE, float(variant) * 2.4, posmod(7 + variant * 11, STEPS))
	return _flat(vertices, indices)

static func _ring(vertices: PackedVector3Array, indices: PackedInt32Array, radius: float, line: float, turn: float, gap: int) -> void:
	var base := vertices.size()
	for step in range(STEPS + 1):
		var angle := TAU * float(step) / float(STEPS)
		var width := line * (0.85 + 0.35 * sin(angle + turn) + 0.12 * sin(3.0 * angle + turn * 2.0))
		var out := Vector3(cos(angle), 0.0, sin(angle))
		vertices.append(out * radius)
		vertices.append(out * (radius - width))
	for step in range(STEPS):
		if step == gap: continue
		var at := base + step * 2
		indices.append_array(PackedInt32Array([at, at + 2, at + 1, at + 1, at + 2, at + 3]))

## One flat triangle from corners in radius units (x, z), wound to face up.
static func _triangle(vertices: PackedVector3Array, indices: PackedInt32Array, radius: float, a: Vector2, b: Vector2, c: Vector2) -> void:
	var base := vertices.size()
	for corner: Vector2 in [a, b, c]: vertices.append(Vector3(corner.x, 0.0, corner.y) * radius)
	# Front faces wind clockwise seen from above.
	indices.append_array(PackedInt32Array([base, base + 1, base + 2] if (b - a).cross(c - a) > 0.0 else [base, base + 2, base + 1]))

## The triangles of a flat shape whose corners go round it from `base`, wound to face up.
static func _fan(indices: PackedInt32Array, base: int, corners: int) -> void:
	for corner in range(1, corners - 1): indices.append_array(PackedInt32Array([base, base + corner, base + corner + 1]))

static func _flat(vertices: PackedVector3Array, indices: PackedInt32Array) -> ArrayMesh:
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	return _shape(vertices, normals, indices)

static func _shape(vertices: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made
