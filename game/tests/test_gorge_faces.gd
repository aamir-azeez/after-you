extends SceneTree
## The gorge's cliff and its pools have no z-fighting faces and no see-through
## gaps, on every stage of every chapter that dresses a gorge, at every level
## the pools take (kit/gorge.gd, content/dressing/*.gd "gorge"):
##  - no camera-facing face of the cliff lies within the chapter camera's
##    depth-step gap (at least 1 cm) of another face on the same plane that it
##    overlaps (two chunks, or a chunk and its core or moss, one on the other),
##  - and no sight line of the chapter camera, which looks one way and may only
##    zoom and slide, crosses the cliff's front plane below the lowest top of
##    the stacks around it and then misses every face (rock, water or the
##    falls), so the sky never shows through.
const Lint = preload("res://tests/test_dressing_lint.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Catalog = preload("res://content/dressing/catalog.gd")
## Two faces closer than this (m) on one plane z-fight on some depth buffers.
const MIN_GAP := 0.01
## Faces share a plane when their normals agree this closely (dot product).
const PARALLEL := 0.9995
## Overlap (m2) under which two faces on a plane only touch.
const MIN_OVERLAP := 0.0001
## The sight lines' spacing (m) across the cliff and up it.
const STEP := 0.25
## Sight lines this much (m) under the skyline must hit something.
const BELOW_SKYLINE := 0.5
## How far past the floors' ends the check reaches (m).
const SIDE_REACH := 5.0

var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
	return value

func _run() -> void:
	for key: String in Registry.keys():
		var gorge: Dictionary = Catalog.for_key(key).get("gorge", {})
		if gorge.is_empty() or not gorge.has("wall"): continue
		var world: Node3D = Lint.dressed_world(root, key)
		var first := true
		for stage: Dictionary in Registry.definition(key).stages:
			Lint.show_dressed_stage(world, key, str(stage.id))
			var faces := faces_of(world)
			# The cliff and what stands against it are the same on every stage.
			if first:
				for line: String in coplanar(world, faces, maxf(Lint.min_gap(world), MIN_GAP)):
					_check(false, "Cliff faces z-fight in %s: %s" % [key, line])
				first = false
			_sky(world, "%s %s" % [key, stage.id], gorge.wall, faces)
		var levels: Dictionary = world.waters.water_levels()
		for body: String in levels:
			var water: Node3D = world.waters.bodies.get(body)
			if not is_instance_valid(water): continue
			var resting := float(water.get_meta("shown"))
			for value: String in levels[body]:
				world.waters.set_level(body, float(levels[body][value]), true)
				_sky(world, "%s with %s at %s" % [key, body, value], gorge.wall, faces_of(world))
			world.waters.set_level(body, resting, true)
		world.queue_free()
	print("GORGE FACES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Every triangle of the world's static scenery and water (spirits left out),
## in the world's own space: [a, b, c, mesh instance, outward normal].
static func faces_of(world: Node3D) -> Array:
	var skip: Array = world.actors.values() if "actors" in world else []
	var out: Array = []
	for node: Node in world.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or Lint._under_any(mi, skip): continue
		var shape := world.global_transform.affine_inverse() * mi.global_transform
		var verts := mi.mesh.get_faces()
		for t in range(0, verts.size(), 3):
			var a: Vector3 = shape * verts[t]
			var b: Vector3 = shape * verts[t + 1]
			var c: Vector3 = shape * verts[t + 2]
			var normal := (c - a).cross(b - a)
			if normal.length() < 0.0004: continue
			out.append([a, b, c, mi, normal.normalized()])
	return out

## Whether a mesh draws both sides of its faces.
static func _double_sided(mi: MeshInstance3D) -> bool:
	var material: Material = mi.material_override
	if material == null and mi.mesh.get_surface_count() > 0: material = mi.mesh.surface_get_material(0)
	if material is StandardMaterial3D: return (material as StandardMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED
	if material is ShaderMaterial: return (material as ShaderMaterial).shader != null and (material as ShaderMaterial).shader.code.contains("cull_disabled")
	return false

static func _in_cliff(mi: Node) -> bool:
	var node: Node = mi
	while node != null:
		if node.name == &"Strata": return true
		node = node.get_parent()
	return false

## Camera-facing faces, one of them the cliff's, on one plane (within `gap`)
## and overlapping: one line per pair of nodes.
static func coplanar(world: Node3D, faces: Array, gap: float) -> Array[String]:
	var toward: Vector3 = world.camera_from().normalized()
	var grid: Dictionary = {}
	for i in range(faces.size()):
		var f: Array = faces[i]
		var centre: Vector3 = (f[0] + f[1] + f[2]) / 3.0
		var cell := Vector3i(floori(centre.x / 2.0), floori(centre.y / 2.0), floori(centre.z / 2.0))
		if not grid.has(cell): grid[cell] = []
		grid[cell].append(i)
	var cliff: Dictionary = {}
	var found: Dictionary = {}
	for i in range(faces.size()):
		var a: Array = faces[i]
		if (a[4] as Vector3).dot(toward) <= 0.05: continue
		if not cliff.has(a[3]): cliff[a[3]] = _in_cliff(a[3])
		if not cliff[a[3]]: continue
		var centre: Vector3 = (a[0] + a[1] + a[2]) / 3.0
		var base := Vector3i(floori(centre.x / 2.0), floori(centre.y / 2.0), floori(centre.z / 2.0))
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for dz in range(-1, 2):
					var cell := base + Vector3i(dx, dy, dz)
					if not grid.has(cell): continue
					for j: int in grid[cell]:
						var b: Array = faces[j]
						if j == i or a[3] == b[3]: continue
						if not cliff.has(b[3]): cliff[b[3]] = _in_cliff(b[3])
						# A pair of cliff faces is met from both sides: look once.
						if cliff[b[3]] and j < i: continue
						if (a[4] as Vector3).dot(b[4]) < PARALLEL: continue
						# The same colour on the same plane shows no seam.
						var look: String = Lint._look(a[3])
						if not look.is_empty() and look == Lint._look(b[3]): continue
						var apart := 0.0
						for p: Vector3 in [b[0], b[1], b[2]]: apart = maxf(apart, absf((a[4] as Vector3).dot(p - (a[0] as Vector3))))
						if apart > gap: continue
						var shared := _overlap(a, b)
						if shared < MIN_OVERLAP: continue
						var line := "%s and %s" % [_label(a[3]), _label(b[3])]
						if not found.has(line): found[line] = {"at": centre, "area": 0.0, "normal": a[4], "apart": apart, "a": [a[0], a[1], a[2]], "b": [b[0], b[1], b[2]]}
						found[line].area += shared
	var lines: Array[String] = []
	for line: String in found:
		var at: Vector3 = found[line].at
		var text := "%s (near %.1f, %.2f, %.1f; %.0f cm2; facing %s, %.1f mm apart)" % [line, at.x, at.y, at.z, float(found[line].area) * 10000.0, found[line].normal, float(found[line].apart) * 1000.0]
		text += " a=%s b=%s" % [found[line].a, found[line].b]
		lines.append(text)
	lines.sort()
	return lines

static func _label(mi: Node) -> String:
	var part := mi.get_parent()
	return "%s/%s" % [str(part.name).replace("@", ""), mi.name]

## The area two triangles on one plane share.
static func _overlap(a: Array, b: Array) -> float:
	var n: Vector3 = a[4]
	var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := n.cross(u)
	var pa := PackedVector2Array()
	var pb := PackedVector2Array()
	for i in range(3):
		pa.append(Vector2(u.dot(a[i]), w.dot(a[i])))
		pb.append(Vector2(u.dot(b[i]), w.dot(b[i])))
	var area := 0.0
	for poly: PackedVector2Array in Geometry2D.intersect_polygons(pa, pb):
		for i in range(poly.size()): area += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(area) * 0.5

## Sight lines of the chapter camera through the cliff's front plane that
## should meet a face and do not.
func _sky(world: Node3D, label: String, wall: Dictionary, faces: Array) -> void:
	var front := float(wall.front) / 100.0
	var verts := PackedVector3Array()
	var tops: Dictionary = {}
	var cliff: Dictionary = {}
	var toward: Vector3 = world.camera_from().normalized()
	var double: Dictionary = {}
	for f: Array in faces:
		var rock: bool = cliff.get_or_add(f[3], _in_cliff(f[3]))
		if not double.has(f[3]): double[f[3]] = _double_sided(f[3])
		# A face turned away from the camera is culled: it shows no more than the sky does.
		var seen: bool = (f[4] as Vector3).dot(toward) > 0.0 or double[f[3]]
		for i in range(3):
			var p: Vector3 = f[i]
			if seen: verts.append(p)
			# The skyline: the highest cliff rock, by metre of the wall.
			if rock:
				var column := roundi(p.x)
				tops[column] = maxf(float(tops.get(column, -INF)), p.y)
	# Where the wall stands open for a falls, the skyline is the lower of the rock either side.
	var columns: Array = tops.keys()
	columns.sort()
	var filled: Dictionary = tops.duplicate()
	for column: int in range(int(columns[0]), int(columns[-1]) + 1):
		if tops.has(column): continue
		var left := column
		while not tops.has(left): left -= 1
		var right := column
		while not tops.has(right): right += 1
		filled[column] = minf(float(tops[left]), float(tops[right]))
	tops = filled
	var mesh := TriangleMesh.new()
	mesh.create_from_faces(verts)
	var direction: Vector3 = -world.camera_from().normalized()
	var floors: Rect2 = world._floors_rect()
	var floor_y: float = world.waters.seabed() + 0.3
	var missed: Array[Vector3] = []
	var x := maxf(floors.position.x - SIDE_REACH, float(wall.from) / 100.0 + 1.0)
	while x < minf(floors.end.x + SIDE_REACH, float(wall.to) / 100.0 - 1.0):
		var skyline := INF
		for column in range(roundi(x) - 2, roundi(x) + 3):
			skyline = minf(skyline, float(tops.get(column, -INF)))
		var y := floor_y
		while y < skyline - BELOW_SKYLINE:
			var at := Vector3(x, y, front)
			if mesh.intersect_ray(at - direction * 80.0, direction).is_empty(): missed.append(at)
			y += STEP
		x += STEP
	# A single missed line is a crack a few centimetres wide between two chunks; a gap is two or more side by side.
	var cells: Dictionary = {}
	for at: Vector3 in missed: cells[Vector2i(roundi(at.x / STEP), roundi(at.y / STEP))] = at
	var gaps: Array[Vector3] = []
	for cell: Vector2i in cells:
		var joined := false
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if (dx != 0 or dy != 0) and cells.has(cell + Vector2i(dx, dy)): joined = true
		if joined: gaps.append(cells[cell])
	missed = gaps
	if missed.is_empty():
		_check(true, "")
		return
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var by_cell: Dictionary = {}
	for at: Vector3 in missed:
		lo = lo.min(at)
		hi = hi.max(at)
		var cell := Vector2i(roundi(at.x / 4.0) * 4, roundi(at.y / 2.0) * 2)
		by_cell[cell] = int(by_cell.get(cell, 0)) + 1
	_check(false, "Sky shows through the gorge in %s: %d sight lines miss every face, x %.1f to %.1f m, y %.1f to %.1f m, by (x, y) cell %s, first at %s" % [label, missed.size(), lo.x, hi.x, lo.y, hi.y, by_cell, missed.slice(0, 6)])
