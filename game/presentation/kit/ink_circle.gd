extends RefCounted
## The stamp keeper's ink, one violet for all of it (INK: prints, pads, the
## knob, what is stamped on paper, his footprints). Dressing data rows:
##   {"kind": "ink_circle", "at": [x, z], "y": cm, "radius": cm, "tilt": degrees,
##    "rot": degrees, "variant": n}
##   {"kind": "ink_steps", "points": [[x, z], [x, z], ...], "y": cm}
## (a row with "at" and no points is a short walk on from there)
## "tilt" stands a print up: 0 lies flat facing up, 90 faces +z (a front face);
## "rot" turns it about the up axis afterwards. "variant" shifts where the print
## is heavy and where it misses. Sit it a hair proud of the face it is stamped
## on. A steps row is footprints left and right of its points in turn, in one
## mesh.

const Primitives = preload("res://presentation/kit/primitives.gd")
## His one ink. keeper_build.py bakes it into his model from this line.
const INK_HEX := "6a4bb5"
const INK := Color(INK_HEX)
const STEPS := 40
## The print's line, as a share of its radius, before the uneven pressure.
const LINE := 0.32
const DEFAULT_RADIUS_CM := 6.0
## Wet ink: a little shine.
const WET := 0.3
## A footprint: its length, how far apart along the walk and how far either side
## of it they fall (metres), how far its toes turn out, and the corners of the
## sole and of each of the three toes.
const FOOT := 0.085
const STRIDE := 0.15
const TRAIL_APART := 0.058
const TOE_OUT := 0.14
const SOLE_CORNERS := 14
const TOE_CORNERS := 8
const STEPS_ALL := 1 << 30
## Metres a steps row with no points walks.
const SHORT_WALK := 0.4
## The ink that pops up where a stamp slams: rings, how long they are about and how far they fly (metres).
const POPS := 5
const POP_TIME := 0.6
const POP_REACH := 0.11

static func radius_of(spec: Dictionary) -> float:
	return float(spec.get("radius", DEFAULT_RADIUS_CM)) / 100.0 * float(spec.get("size", 1.0))

static func build(root: Node3D, spec: Dictionary) -> MeshInstance3D:
	var radius := radius_of(spec)
	var mark := _ink(mesh(radius, int(spec.get("variant", 0))), spec, root)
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

## The walk's footprints along the row's points, which are floor coordinates: root
## stands at the floor's origin, or at "at" if given.
static func build_steps(root: Node3D, spec: Dictionary) -> MeshInstance3D:
	var mark := _ink(steps_mesh(points(spec)), spec, root)
	mark.position = -Vector3(root.position.x, 0.0, root.position.z)
	return mark

## The first `share` of a steps row's footprints, on what build_steps() made: drawn again only as another one lands.
static func walk_so_far(mark: MeshInstance3D, spec: Dictionary, share: float) -> void:
	var path := points(spec)
	var length := 0.0
	for leg in range(path.size() - 1): length += path[leg].distance_to(path[leg + 1])
	var printed := floori(length * clampf(share, 0.0, 1.0) / STRIDE + 0.5)
	if int(mark.get_meta(&"printed", -1)) == printed: return
	mark.set_meta(&"printed", printed)
	mark.mesh = steps_mesh(path, printed)

## The footprints along `path`, or only the first `most` of them.
static func steps_mesh(path: PackedVector2Array, most: int = STEPS_ALL) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	# Metres walked to the next print, carried round each corner.
	var next := STRIDE * 0.5
	var walked := 0.0
	var step := 0
	for leg in range(path.size() - 1):
		var span := path[leg + 1] - path[leg]
		var length := span.length()
		if length <= 0.0: continue
		var ahead := span / length
		while next <= walked + length and step < most:
			var side := 1.0 if step % 2 == 0 else -1.0
			var across := Vector2(ahead.y, -ahead.x)
			_foot(vertices, indices, path[leg] + ahead * (next - walked) + across * TRAIL_APART * side, ahead.rotated(-TOE_OUT * side))
			step += 1
			next += STRIDE
		walked += length
	return _flat(vertices, indices)

## One footprint flat on the floor, its middle at `at`, pointing `ahead`: a sole, broader in front than at the heel,
## and three round toes just clear of it.
static func _foot(vertices: PackedVector3Array, indices: PackedInt32Array, at: Vector2, ahead: Vector2) -> void:
	var across := Vector2(ahead.y, -ahead.x)
	var oval := func(middle: Vector2, half: Vector2, taper: float, corners: int) -> void:
		var base := vertices.size()
		for corner in range(corners):
			var way := Vector2.from_angle(TAU * float(corner) / float(corners))
			var point := (middle + Vector2(way.x * half.x * (1.0 + taper * way.y), way.y * half.y)) * FOOT
			var out := at + across * point.x + ahead * point.y
			vertices.append(Vector3(out.x, 0.0, out.y))
		_fan(indices, base, corners)
	oval.call(Vector2(0.0, -0.13), Vector2(0.27, 0.35), 0.22, SOLE_CORNERS)
	for toe: Vector2 in [Vector2(-0.23, 0.34), Vector2(0.0, 0.41), Vector2(0.23, 0.34)]:
		oval.call(toe, Vector2(0.1, 0.1), 0.0, TOE_CORNERS)

## The rings a slam throws up, hidden until pose_pops() moves them, as children of `root` at its origin.
static func pops(root: Node3D, radius: float) -> Array[MeshInstance3D]:
	var made: Array[MeshInstance3D] = []
	for pop in range(POPS):
		made.append(_ink(mesh(radius, pop), {}, root))
		made[pop].visible = false
	return made

## `age` seconds after the hit (before 0, not yet): each ring flies out from `from` in a small arc and is gone.
static func pose_pops(made: Array[MeshInstance3D], from: Vector3, age: float) -> void:
	var share := age / POP_TIME
	for pop in range(made.size()):
		made[pop].visible = share >= 0.0 and share < 1.0
		if not made[pop].visible: continue
		var way := Vector2.from_angle(TAU * (float(pop) + 0.3 * sin(float(pop) * 2.1)) / float(made.size()))
		var out := 1.0 - (1.0 - share) * (1.0 - share)
		made[pop].position = from + Vector3(way.x, 0.0, way.y) * POP_REACH * (0.5 + out) + Vector3.UP * POP_REACH * 1.6 * sin(PI * share * 0.8)
		made[pop].scale = Vector3.ONE * minf(0.5 + share * 3.0, 1.0) * minf((1.0 - share) * 3.0, 1.0)
		# leaning out, so each shows its hole to a camera looking down
		made[pop].rotation = Vector3(way.y * 0.5, 0.0, -way.x * 0.5)

static func _ink(shape: Mesh, spec: Dictionary, root: Node3D) -> MeshInstance3D:
	var mark := Primitives.mesh_node(shape, Primitives.shared_material(Color(spec.get("color", INK)), WET), Vector3.ZERO, root)
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mark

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
	# A walk shorter than a step has nothing to draw.
	if indices.is_empty(): return made
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made
