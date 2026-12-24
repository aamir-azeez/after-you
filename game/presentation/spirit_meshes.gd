extends RefCounted
## The spirit's body meshes, built once from spirit_look.gd's proportions and
## shared by every spirit: a rounded box head, a small bowl torso, a foot and
## the leaf. Light enough for many spirits on a phone (about 2,600 triangles
## for a whole spirit, fewer than the spheres it replaced), with smooth normals. Each mesh's origin is its part's
## pivot (the arm's is its shoulder): the head's and torso's centres, the foot's centre, the leaf's stalk.

const Look = preload("res://presentation/spirit_look.gd")

static var _cache: Dictionary = {}

static func head() -> ArrayMesh:
	return _cached("head", func() -> ArrayMesh: return _superellipsoid(Look.HEAD_HALF, Look.HEAD_POWER, 20, 36))

static func torso() -> ArrayMesh:
	return _cached("torso", func() -> ArrayMesh: return _superellipsoid(Look.TORSO_HALF, Look.TORSO_POWER, 10, 20))

static func foot() -> ArrayMesh:
	return _cached("foot", func() -> ArrayMesh: return _superellipsoid(Look.FOOT_HALF, 2.0, 8, 16))

## Finer head, torso and foot for big pip previews only (kit/pip_stage.gd): at that size the
## world's cheaper ones show facets. In-world spirits never use these, so the world's
## triangle budget stays as it was.
static func head_fine() -> ArrayMesh:
	return _cached("head_fine", func() -> ArrayMesh: return _superellipsoid(Look.HEAD_HALF, Look.HEAD_POWER, 28, 56))

static func torso_fine() -> ArrayMesh:
	return _cached("torso_fine", func() -> ArrayMesh: return _superellipsoid(Look.TORSO_HALF, Look.TORSO_POWER, 16, 32))

static func foot_fine() -> ArrayMesh:
	return _cached("foot_fine", func() -> ArrayMesh: return _superellipsoid(Look.FOOT_HALF, 2.0, 12, 24))

## A stubby arm: a round-ended capsule from its shoulder (the origin) to a hand ARM_LENGTH up +Y. Drawn only in a hurrah.
const ARM_LENGTH := 0.55
const ARM_RADIUS := 0.055

static func arm() -> ArrayMesh:
	return _cached("arm", _arm)

## A little tongue: a flat, round-ended slip from its root (the origin) to a tip TONGUE_LENGTH out along +Z. Drawn only in a lick.
const TONGUE_LENGTH := 0.19
const TONGUE_HALF := Vector2(0.058, 0.021)

static func tongue() -> ArrayMesh:
	return _cached("tongue", _tongue)

static func _tongue() -> ArrayMesh:
	var shape := CapsuleMesh.new()
	shape.radius = TONGUE_HALF.x
	shape.height = TONGUE_LENGTH + TONGUE_HALF.x
	shape.radial_segments = 16
	shape.rings = 5
	var surface := SurfaceTool.new()
	var flat := Basis.from_scale(Vector3(1.0, TONGUE_HALF.y / TONGUE_HALF.x, 1.0)) * Basis(Vector3.RIGHT, PI * 0.5)
	surface.append_from(shape, 0, Transform3D(flat, Vector3(0, 0, (TONGUE_LENGTH - TONGUE_HALF.x) * 0.5)))
	return surface.commit()

static func _arm() -> ArrayMesh:
	var shape := CapsuleMesh.new()
	shape.radius = ARM_RADIUS
	shape.height = ARM_LENGTH + ARM_RADIUS * 2.0
	shape.radial_segments = 12
	shape.rings = 4
	var surface := SurfaceTool.new()
	surface.append_from(shape, 0, Transform3D(Basis.IDENTITY, Vector3(0, ARM_LENGTH * 0.5, 0)))
	return surface.commit()

static func leaf() -> ArrayMesh:
	return _cached("leaf", _leaf)

## Where the head's surface is in `direction` from its centre (head space),
## and the surface's outward normal there: for setting things on the head.
static func head_surface(direction: Vector3) -> Array[Vector3]:
	var unit := direction.normalized()
	var point := unit * _reach(unit, Look.HEAD_HALF, Look.HEAD_POWER)
	return [point, _normal(point, Look.HEAD_HALF, Look.HEAD_POWER)]

## The same for the torso (torso space, its centre the origin).
static func torso_surface(direction: Vector3) -> Array[Vector3]:
	var unit := direction.normalized()
	var point := unit * _reach(unit, Look.TORSO_HALF, Look.TORSO_POWER)
	return [point, _normal(point, Look.TORSO_HALF, Look.TORSO_POWER)]

## Where `point` (head space) lies against the head's surface: below 1
## inside, 1 on it, above 1 outside.
static func head_level(point: Vector3) -> float:
	var half := Look.HEAD_HALF
	return pow(absf(point.x / half.x), Look.HEAD_POWER) + pow(absf(point.y / half.y), Look.HEAD_POWER) + pow(absf(point.z / half.z), Look.HEAD_POWER)

static func _cached(key: String, build: Callable) -> ArrayMesh:
	if not _cache.has(key): _cache[key] = build.call()
	return _cache[key]

## |x/a|^p + |y/b|^p + |z/c|^p = 1: each direction of a UV sphere pushed out to
## the surface, with the surface's own normal.
static func _superellipsoid(half: Vector3, power: float, rings: int, segments: int) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in range(rings + 1):
		var lat := PI * float(ring) / float(rings)
		for segment in range(segments + 1):
			var lon := TAU * float(segment) / float(segments)
			var direction := Vector3(sin(lat) * sin(lon), cos(lat), sin(lat) * cos(lon))
			var point := direction * _reach(direction, half, power)
			surface.set_normal(_normal(point, half, power))
			surface.add_vertex(point)
	_grid(surface, rings, segments)
	return surface.commit()

static func _reach(direction: Vector3, half: Vector3, power: float) -> float:
	var sum := pow(absf(direction.x / half.x), power) + pow(absf(direction.y / half.y), power) + pow(absf(direction.z / half.z), power)
	return pow(sum, -1.0 / power)

static func _normal(point: Vector3, half: Vector3, power: float) -> Vector3:
	var gradient := Vector3(
		signf(point.x) * pow(absf(point.x / half.x), power - 1.0) / half.x,
		signf(point.y) * pow(absf(point.y / half.y), power - 1.0) / half.y,
		signf(point.z) * pow(absf(point.z / half.z), power - 1.0) / half.z)
	return gradient.normalized() if gradient.length_squared() > 0.0 else Vector3.UP

## Triangles over a (rings + 1) x (segments + 1) vertex grid, wound for
## Godot's clockwise front faces seen from outside.
static func _grid(surface: SurfaceTool, rings: int, segments: int) -> void:
	var row := segments + 1
	for ring in range(rings):
		for segment in range(segments):
			var a := ring * row + segment
			var b := a + row
			surface.add_index(a)
			surface.add_index(a + 1)
			surface.add_index(b)
			surface.add_index(a + 1)
			surface.add_index(b + 1)
			surface.add_index(b)

## A plump teardrop: narrow at the stalk (the origin), broad and round at the
## top, flat front to back. Cross sections are ellipses.
static func _leaf() -> ArrayMesh:
	var rings := 10
	var segments := 12
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points: Array[Vector3] = []
	# The stalk starts a little inside the head so the leaf never floats.
	var base := -0.02
	for ring in range(rings + 1):
		var t := float(ring) / float(rings)
		var y := base + (Look.LEAF_LENGTH - base) * t
		var half_width := Look.leaf_half_width(t) * Look.LEAF_WIDTH * 0.5
		for segment in range(segments + 1):
			var angle := TAU * float(segment) / float(segments)
			var point := Vector3(cos(angle) * half_width, y, sin(angle) * half_width * Look.LEAF_THICKNESS / Look.LEAF_WIDTH)
			points.append(point.rotated(Vector3.RIGHT, -Look.LEAF_TIP_BACK))
	# Unindexed first, then joined; the generated normals are smooth.
	var row := segments + 1
	for ring in range(rings):
		for segment in range(segments):
			var a := ring * row + segment
			var b := a + row
			for corner: int in [a, a + 1, b, a + 1, b + 1, b]: surface.add_vertex(points[corner])
	surface.index()
	surface.generate_normals()
	return surface.commit()
