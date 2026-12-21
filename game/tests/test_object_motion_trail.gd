extends SceneTree
const Trail = preload("res://presentation/object_motion_trail.gd")
const SeedTrail = preload("res://presentation/seed_motion_trail.gd")
var failures := 0
func _initialize() -> void: _run.call_deferred()
func check(value: bool, message: String) -> void:
	if not value: failures += 1; push_error(message)
func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	world.set_process(true)
	var object := Node3D.new()
	world.add_child(object)
	var trail := Trail.new()
	trail.configure(world, object, 0.13)
	world.add_child(trail)
	trail.set_process(false)
	trail.set_quality("high")
	trail.set_motion_allowed(true)
	var lengths: Array[float] = []
	for fps in [30, 60, 120]:
		trail.reset()
		object.position = Vector3.ZERO
		trail.advance(1.0/fps,false)
		for frame in range(1,fps+1):
			# The actual object moves at 30 Hz, even when rendering faster.
			object.position.x = float(floori(float(frame)*30.0/fps)) * 0.08
			trail.advance(1.0/fps,false)
		check(trail._mesh.visible,"Moving 30 Hz object produces exposure at %d fps" % fps)
		lengths.append(trail._mesh.scale.y)
	check(absf(lengths.max()-lengths.min()) < 0.015,"Exposure duration is independent of render rate")
	var original_transform := trail._mesh.global_transform
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(500,100,30)
	trail.advance(1.0/120,false)
	check(trail._mesh.global_transform.is_equal_approx(original_transform),"Camera movement cannot move an object wake")
	for frame in range(24): trail.advance(1.0/120,false)
	check(not trail._mesh.visible,"Stationary object fades without leaving a duplicate")
	object.position.x += 0.08
	trail.advance(1.0/30,false)
	trail.set_motion_allowed(false)
	check(not trail._mesh.visible,"Held/socketed objects clear immediately")
	trail.set_motion_allowed(true)
	trail.advance(1.0/30,false)
	object.position.x += 0.08
	trail.advance(1.0/30,false)
	check(trail._mesh.visible,"Exposure returns after release and actual motion")
	trail.advance(1.0/30,true)
	check(not trail._mesh.visible,"Reduced motion removes exposure")
	trail.set_quality("low")
	object.position.x += 0.08
	trail.advance(1.0/30,false)
	check(not trail._mesh.visible,"Low graphics removes exposure")
	trail.set_quality("high")
	trail.advance(1.0/30,false)
	object.position.x += 20.0
	trail.advance(1.0/30,false)
	check(not trail._mesh.visible,"Teleport never streaks across the level")
	trail.advance(1.0/30,false)
	object.position.x += 0.08
	trail.advance(1.0/30,false)
	world.set_process(false)
	trail._process(0.0)
	check(not trail._mesh.visible,"Suspended world clears exposure before pause rendering")
	world.queue_free()
	await process_frame
	await curved_seed()
	print("OBJECT MOTION TRAIL: %d failures" % failures)
	quit(1 if failures else 0)
func curved_seed() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var object := Node3D.new()
	world.add_child(object)
	var trail := SeedTrail.new()
	trail.configure(world, object, 0.13)
	world.add_child(trail)
	trail.set_process(false)
	trail.set_quality("high")
	trail.set_motion_allowed(true)
	for frame in range(24):
		var t := float(frame) / 60.0
		object.position=Vector3(t * 2.4, 4.0 * t * (1.0-t), 0)
		trail.advance(1.0/60.0, false)
	var tube := SeedTrail.tube_mesh()
	var count := int(trail._material.get_shader_parameter("count"))
	var path: PackedVector4Array = trail._material.get_shader_parameter("path")
	check(trail._mesh.visible and trail._mesh.mesh == tube and tube.get_surface_count() == 1 and count == trail._points.size(),"Curved seed exposure draws one shared fixed tube from its own history")
	check(Vector3(path[count - 1].x, path[count - 1].y, path[count - 1].z).is_equal_approx(object.global_position) and path[count - 1].w > 0.9 and path[0].w < path[count - 1].w,"The newest sample is the seed itself and older samples fade")
	var geometry: Array = tube.surface_get_arrays(0)
	var uv: PackedVector2Array = geometry[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = geometry[Mesh.ARRAY_INDEX]
	check(uv.size() == SeedTrail.MAX_POINTS * SeedTrail.SIDES and indices.size() == (SeedTrail.MAX_POINTS - 1) * SeedTrail.SIDES * 6,"The tube has a ring for every history sample, built once")
	var straight: Array[Vector3] = [Vector3.ZERO, Vector3(0.1, 0, 0), Vector3(0.2, 0, 0)]
	var a: Array = _tube_vertex(uv[indices[0]], straight)
	var b: Array = _tube_vertex(uv[indices[1]], straight)
	var c: Array = _tube_vertex(uv[indices[2]], straight)
	check((b[0]-a[0]).cross(c[0]-a[0]).dot(a[1]) < 0.0,"Curved tube uses Godot clockwise front faces with outward normals")
	var middle: Vector3 = trail._points[trail._points.size()/2]
	var chord_middle: Vector3 = trail._points.front().lerp(trail._points.back(),0.5)
	check(middle.y > chord_middle.y + 0.08,"Seed history follows an arc instead of a straight velocity bar")
	var retained: Vector3 = trail._points[10]
	var transform: Transform3D = trail._mesh.global_transform
	object.position += Vector3(0.04,-0.01,0)
	trail.advance(1.0/60.0,false)
	check(trail._points[10] == retained and trail._mesh.global_transform == transform,"Turning seed cannot pivot or move the older exposure")
	for frame in range(100):
		object.position.x += 0.01
		trail.advance(1.0/120.0,false)
	check(trail._points.size() <= SeedTrail.MAX_POINTS,"Curved exposure has a fixed history budget")
	check(SeedTrail.tube_mesh() == tube and tube.get_surface_count() == 1,"Moving the seed uploads only its history, never a new mesh")
	for fps in [30, 60, 120, 240]:
		trail.reset()
		for frame in range(fps):
			object.position=Vector3(float(frame) / fps * 2.4,0,0)
			trail.advance(1.0/fps,false)
		check(trail._ages.front() >= 0.35 and trail._ages.front() <= 0.401,"Seed exposure preserves time window at %d fps" % fps)
		check(trail._points.size() <= SeedTrail.MAX_POINTS,"Sample ceiling bounds geometry at %d fps" % fps)
	trail.advance(1.0/60.0,true)
	check(trail._points.is_empty() and not trail._mesh.visible,"Reduced motion removes all seed history")
	trail.set_motion_allowed(false)
	check(trail._points.is_empty(),"Catch clears the curved seed history")
	trail.set_motion_allowed(true)
	for frame in range(8):
		object.position.x += 0.04
		trail.advance(1.0/60.0,false)
	trail.set_quality("low")
	check(trail._points.is_empty() and not trail._mesh.visible,"Low graphics clears curved exposure immediately")
	trail.set_quality("high")
	for frame in range(8):
		object.position.x += 0.04
		trail.advance(1.0/60.0,false)
	world.set_process(false)
	trail._process(0.0)
	check(trail._points.is_empty() and not trail._mesh.visible,"Pausing clears historic seed geometry")
	world.queue_free()
	await process_frame
## The seed tube shader's vertex, mirrored: [position, outward normal].
static func _tube_vertex(uv: Vector2, points: Array[Vector3]) -> Array:
	var last := points.size() - 1
	var i := mini(int(uv.y + 0.5), last)
	var tangent := (points[mini(i + 1, last)] - points[maxi(i - 1, 0)]).normalized()
	var across := tangent.cross(Vector3.UP if absf(tangent.y) < 0.95 else Vector3.RIGHT).normalized()
	var vertical := tangent.cross(across).normalized()
	var normal := across * cos(TAU * uv.x) + vertical * sin(TAU * uv.x)
	return [points[i] + normal * 0.05, normal]
