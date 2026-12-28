extends RefCounted
## World kit: a piece's real outline where it meets the water, for the shared waterline foam (kit/waterline_foam.gd) to
## hug. of() cuts a node's meshes with the plane y = `slice` (the piece's own space) and keeps the outer edge of the cut (its convex hull)
## as BINS distances from the cut's middle, measured against the cut's own box (so one outline serves every stretch of
## the same mesh). Those distances sit in one shared texture, a row an outline, that the foam shader reads; the foam
## then draws along the true edge (a pointed bow, a stone's corners) instead of a rounded box.
##
## Cheap by build: an outline is worked out once per mesh set and slice (cached), never per frame; the texture is made
## once (BINS x ROWS bytes x 4) and changes only when a new outline first appears. Empty when there is nothing to cut
## (the foam then falls back to its rounded ring).
const LazyScripts = preload("res://services/lazy_scripts.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
## Distances a row holds, round the cut, and rows (outlines) the texture holds.
const BINS := 64
const ROWS := 64
## The rays are cast from the box middle; a cut's box is at least this wide (m).
const MIN_SIZE := 0.02

static var _texture: ImageTexture
static var _image: Image
static var _rows: Dictionary = {}
static var _next := 0

## The outline of `root`'s meshes cut at height `slice` in root's own space: {"row", "centre" (x, z of the cut's box
## middle, root's space), "size" (x, z of its box)}; empty if nothing is cut there or every row is taken.
static func of(root: Node3D, slice: float, only: Array = [], snug: bool = false) -> Dictionary:
	var meshes := meshes_of(root, only)
	if meshes.is_empty(): return {}
	var key := str(snappedf(slice, 0.001)) + ("s" if snug else "")
	for entry: Array in meshes: key += "|%d|%s" % [(entry[0] as Mesh).get_instance_id(), str((entry[1] as Transform3D))]
	if _rows.has(key): return _rows[key]
	var found := _cut(meshes, slice, -1, snug)
	_rows[key] = found
	return found

## The outline of a moving hull's `meshes` (meshes_of()) at height `slice`,
## cut afresh into one row kept under `key`; empty while it is clear of the level.
static func live(key: String, meshes: Array, slice: float) -> Dictionary:
	if ring_of(meshes, slice).is_empty(): return {}
	var found := _cut(meshes, slice, int((_rows.get(key, {}) as Dictionary).get("row", -1)))
	if not found.is_empty(): _rows[key] = found
	return found

## [mesh, transform] of every shown mesh under `root`, in root's own space. With `only`, those of the nodes so named
## (and what they carry).
static func meshes_of(root: Node3D, only: Array = []) -> Array:
	var meshes: Array = []
	if only.is_empty(): _gather(root, Transform3D.IDENTITY, meshes)
	for name: String in only:
		var part := root.find_child(name, true, false) as Node3D
		if part == null: continue
		var xform := part.transform
		var above := part.get_parent() as Node3D
		while above != null and above != root:
			xform = above.transform * xform
			above = above.get_parent() as Node3D
		_gather(part, xform, meshes)
	return meshes

## The outer edge (x, z, closed) of where `meshes` cross height `level`; empty
## if they do not.
static func ring_of(meshes: Array, level: float) -> PackedVector2Array:
	var segments := _crossings(meshes, level)
	if segments.size() < 6: return PackedVector2Array()
	var ring := Geometry2D.convex_hull(segments)
	return ring if ring.size() >= 4 else PackedVector2Array()

## Where each triangle of `meshes` crosses height `level`, a pair of points (x, z) a crossing.
static func _crossings(meshes: Array, level: float) -> PackedVector2Array:
	var segments := PackedVector2Array()
	for entry: Array in meshes:
		var faces: PackedVector3Array = (entry[0] as Mesh).get_faces()
		for tri in range(0, faces.size() - 2, 3):
			var cuts := PackedVector2Array()
			for edge in 3:
				var a: Vector3 = (entry[1] as Transform3D) * faces[tri + edge]
				var b: Vector3 = (entry[1] as Transform3D) * faces[tri + (edge + 1) % 3]
				if (a.y > level) != (b.y > level):
					var at := (level - a.y) / (b.y - a.y)
					cuts.append(Vector2(lerpf(a.x, b.x, at), lerpf(a.z, b.z, at)))
			if cuts.size() == 2: segments.append_array(cuts)
	return segments

## The texture the foam shader reads rows from (made on first ask).
static func texture() -> ImageTexture:
	if _texture == null:
		_image = Image.create_empty(BINS, ROWS, false, Image.FORMAT_RGBA8)
		_texture = ImageTexture.create_from_image(_image)
		SessionRelease.on_exit(Callable(LazyScripts.fetch("res://presentation/kit/hull_outline.gd"), "release_cached"))
	return _texture

## Lets go of the texture and the cut outlines (SessionRelease calls this at shutdown).
static func release_cached() -> void:
	_texture = null
	_image = null
	_rows.clear()
	_next = 0

static func _gather(node: Node, xform: Transform3D, into: Array) -> void:
	if node is MeshInstance3D:
		var instance := node as MeshInstance3D
		if instance.visible and instance.mesh != null: into.append([instance.mesh, xform])
	for child in node.get_children():
		if child is Node3D and not (child as Node3D).visible: continue
		var local := (child as Node3D).transform if child is Node3D else Transform3D.IDENTITY
		_gather(child, xform * local, into)

## The cut itself: the segments where the triangles cross y = slice, then the farthest one along each of BINS rays.
static func _cut(meshes: Array, slice: float, row: int = -1, snug: bool = false) -> Dictionary:
	var low := INF
	var high := -INF
	for entry: Array in meshes:
		for point: Vector3 in (entry[0] as Mesh).get_faces():
			var height: float = ((entry[1] as Transform3D) * point).y
			low = minf(low, height)
			high = maxf(high, height)
	if high - low < 0.002: return {}
	# The outline is the cut's convex hull: logs of different lengths, gaps between planks and a rope's loop make no ragged edge.
	# A `snug` one (a float's) is the cut's own farthest edge instead, so it follows staggered log ends.
	var segments := PackedVector2Array()
	var level := clampf(slice, low + 0.001, high - 0.001)
	if snug: segments = _crossings(meshes, level)
	else:
		var ring := ring_of(meshes, level)
		for index in range(ring.size() - 1):
			segments.append(ring[index])
			segments.append(ring[index + 1])
	if segments.size() < 6: return {}
	var box := Rect2(segments[0], Vector2.ZERO)
	for point in segments: box = box.expand(point)
	var size := Vector2(maxf(box.size.x, MIN_SIZE), maxf(box.size.y, MIN_SIZE))
	var centre := box.get_center()
	var reach := PackedFloat32Array()
	reach.resize(BINS)
	for bin in BINS:
		var angle := TAU * float(bin) / float(BINS)
		var ray := Vector2(cos(angle), sin(angle))
		var far := 0.0
		for index in range(0, segments.size(), 2):
			var hit := _hit(ray, (segments[index] - centre) / size, (segments[index + 1] - centre) / size)
			far = maxf(far, hit)
		reach[bin] = far
	_fill(reach)
	if snug: reach = _spread(_spread(reach, true), false)
	row = _store(reach, row)
	if row < 0: return {}
	return {"row": row, "centre": centre, "size": size}

## Each bin's reach as the most (or the least) of it and its neighbours; most then least closes a narrow notch (a gap
## between two logs) and keeps every step.
static func _spread(reach: PackedFloat32Array, most: bool) -> PackedFloat32Array:
	var spread := reach.duplicate()
	for bin in BINS:
		for step: int in [-2, -1, 1, 2]:
			var other := reach[posmod(bin + step, BINS)]
			spread[bin] = maxf(spread[bin], other) if most else minf(spread[bin], other)
	return spread

## How far along `ray` (from the origin) it meets the segment a to b (0 if it does not).
static func _hit(ray: Vector2, a: Vector2, b: Vector2) -> float:
	var edge := b - a
	var denom := ray.x * edge.y - ray.y * edge.x
	if absf(denom) < 0.000001: return 0.0
	var along := (a.x * edge.y - a.y * edge.x) / denom
	var across := (a.x * ray.y - a.y * ray.x) / denom
	if along > 0.0 and across >= -0.0001 and across <= 1.0001: return along
	return 0.0

## A ray that met nothing (a hollow in the cut) takes the mean of the nearest hits either side.
static func _fill(reach: PackedFloat32Array) -> void:
	for bin in BINS:
		if reach[bin] > 0.0: continue
		var before := 0.0
		var after := 0.0
		for step in range(1, BINS):
			if before <= 0.0: before = reach[(bin - step + BINS) % BINS]
			if after <= 0.0: after = reach[(bin + step) % BINS]
			if before > 0.0 and after > 0.0: break
		reach[bin] = maxf(before, after) if minf(before, after) <= 0.0 else (before + after) * 0.5

## Writes a row (16 bits a distance: red high byte, green low) and returns it: over `row` when given, else a new one, -1 when the texture is full.
static func _store(reach: PackedFloat32Array, row: int = -1) -> int:
	if row < 0:
		if _next >= ROWS: return -1
		texture()
		row = _next
		_next += 1
	for bin in BINS:
		var packed := clampi(roundi(reach[bin] * 65535.0), 0, 65535)
		_image.set_pixel(bin, row, Color8(packed >> 8, packed & 255, 0, 255))
	_texture.update(_image)
	return row
