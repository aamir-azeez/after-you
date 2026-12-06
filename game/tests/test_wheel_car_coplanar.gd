extends SceneTree
## The Falls mill wheel ride (kit/pieces/lift.gd) at its stops and between: no
## face of the car (bucket, arm, wheel, post) lies in the plane of a face of the
## floors or the other scenery round it, within 5 mm, where the two overlap and
## face the same way (two such faces flicker against each other). Faces inside
## the car are checked against each other the same way.
const Registry = preload("res://services/chapter_registry.gd")
const Catalog = preload("res://core/journey/the_falls_catalog.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
## Planes closer than this (m) fight; faces overlapping by less than OVERLAP (m)
## on either side only touch.
const NEAR := 0.005
const OVERLAP := 0.002
var checks := 0
var failures := 0
var _count := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	MemoryTrace.enabled = false
	root.size = Vector2i(1280, 720)
	var level: Dictionary = Catalog.definition()
	var world: Node3D = Registry.world_script("the-falls@1").new()
	root.add_child(world)
	world.reduced_motion = true
	world.load_level(level)
	for stage: Dictionary in level.stages:
		if stage.id == "the-old-mill": await world.show_stage(stage)
	world.set_process(false)
	var lift: RefCounted = world.new_pieces._platforms[0].piece
	_check(lift.style == "wheel", "The old mill's lift is the wheel ride")
	for height: float in [3.2, 3.5, 3.9, 4.2, 4.4]:
		lift.set_height(height)
		lift.arrive(0.0)
		_stop(world.terrain, lift, height)
	print("WHEEL CAR COPLANAR: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	quit(1 if failures else 0)

## The car's faces against every other face the scenery has near it, at `height`.
func _stop(terrain: Node3D, lift: RefCounted, height: float) -> void:
	var car: Array = []
	for node: Node in [lift.root, lift._rim, lift._arm] + terrain.find_children("ride_post", "Node3D", true, false): car.append_array(_meshes(node))
	var box: AABB = _box(car[0])
	for mesh: MeshInstance3D in car: box = box.merge(_box(mesh))
	box = box.grow(0.3)
	var car_faces: Array = []
	for mesh: MeshInstance3D in car: car_faces.append_array(_faces(mesh, true))
	var others: Array = []
	for mesh: MeshInstance3D in _meshes(terrain):
		if mesh in car or not _box(mesh).intersects(box): continue
		others.append_array(_faces(mesh, false))
	var seen := {}
	for a: Dictionary in car_faces:
		# Faces on the underside are never seen from the play camera.
		if a.axis == 1 and a.sign: continue
		# Inside the car only the bucket's horizontal faces count (its floor planks and beam tops).
		for b: Dictionary in others + (car_faces if a.axis == 1 else []):
			if b.id == a.id or (b.car and b.id < a.id) or (b.car and (b.axis != 1 or not a.name.ends_with("ride_cabin") or not b.name.ends_with("ride_cabin"))): continue
			if _fight(a, b): seen["%s%s %.3f %s %s <> %s %s" % ["xyz"[a.axis], "+" if a.sign else "-", a.plane, a.name, a.at, b.name, b.at]] = true
	_check(seen.is_empty(), "At height %.2f no two faces round the car share a plane: %d pairs, first %s" % [height, seen.size(), seen.keys().slice(0, 12)])

func _fight(a: Dictionary, b: Dictionary) -> bool:
	if a.axis != b.axis or a.sign != b.sign or absf(a.plane - b.plane) >= NEAR: return false
	var u: int = (a.axis + 1) % 3
	var v: int = (a.axis + 2) % 3
	return minf(a.hi[u], b.hi[u]) - maxf(a.lo[u], b.lo[u]) > OVERLAP and minf(a.hi[v], b.hi[v]) - maxf(a.lo[v], b.lo[v]) > OVERLAP

func _meshes(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D and node.mesh != null and node.is_visible_in_tree(): out.append(node)
	for child: Node in node.get_children(): out.append_array(_meshes(child))
	return out

func _box(mesh: MeshInstance3D) -> AABB:
	return mesh.global_transform * mesh.mesh.get_aabb()

## The mesh's axis-aligned triangles in world space: the plane, which way it faces
## (by the triangle's winding: Godot winds front faces clockwise, so a top face's
## normal comes out negative; `sign` true is a face turned away from the viewer on
## y) and the box it covers.
func _faces(mesh: MeshInstance3D, car: bool) -> Array:
	var out: Array = []
	var kept := {}
	var points: PackedVector3Array = mesh.mesh.get_faces()
	var xform := mesh.global_transform
	for index in range(0, points.size() - 2, 3):
		var a: Vector3 = xform * points[index]
		var b: Vector3 = xform * points[index + 1]
		var c: Vector3 = xform * points[index + 2]
		var normal := (b - a).cross(c - a)
		if normal.length() < 1e-9: continue
		normal = normal.normalized()
		for axis in range(3):
			if absf(normal[axis]) < 0.9999: continue
			var key := [axis, normal[axis] > 0.0, snappedf(a[axis], 0.00001), (a.min(b).min(c) * 100000.0).round(), (a.max(b).max(c) * 100000.0).round()]
			# The two triangles of one quad are one face.
			if kept.has(key): continue
			kept[key] = true
			_count += 1
			out.append({"car": car, "axis": axis, "sign": normal[axis] > 0.0, "plane": a[axis], "lo": a.min(b).min(c), "hi": a.max(b).max(c), "name": str(mesh.get_parent().name) + "/" + str(mesh.name), "mesh": mesh.get_instance_id(), "id": _count, "at": ((a.min(b).min(c) + a.max(b).max(c)) * 50.0).round() / 100.0})
	return out

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
		print("FAIL: " + label)
