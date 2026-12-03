extends SceneTree
## One still of a stage's real world from the game's own follow camera, put
## where you say: a before/after of the same view. A rendered run on an
## invisible TEMP copy only (render_kit.gd).
##   --key=<chapter key> --stage=<stage id> --out=<folder> --look=x,y,z (metres, or give --shots)
##   [--size=5.8] [--name=still] [--pick=x,y;x,y]
##   or --shots=name:x,y,z:size[:px,py~px,py];name:... for several stills in one run
## --pick=x,y;x,y prints, for each screen pixel, every mesh the pixel's ray crosses
## nearest first (surfaces that z-fight sit within millimetres of each other).
## --size is the view height in metres (the follow camera's own size, times
## its pinch zoom between 0.75 and 1.6 in The Falls).
const Kit = preload("res://tests/level_tools/render_kit.gd")
const Stages = preload("res://tests/level_tools/level_stages.gd")
const Shots = preload("res://tests/level_tools/stage_shots.gd")
const Registry = preload("res://services/chapter_registry.gd")

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var options := Kit.args()
	var layout := Kit.layout(options)
	if layout.has("error") or not options.has("out") or not (options.has("look") or options.has("shots")) or not options.has("stage") or DisplayServer.get_name() == "headless":
		print("NOTE Give --key, --stage, --look=x,y,z and --out on a rendered run")
		quit(2)
		return
	var level: Dictionary = layout.level
	var world: Node3D = Registry.world_script(str(layout.key)).new()
	root.add_child(world)
	world.configure_camera_exploration(func() -> bool: return false, func(_point: Vector2) -> bool: return false)
	await world.load_level(level)
	var index := -1
	for i in range(level.stages.size()):
		if level.stages[i].id == str(options.stage): index = i
	if index < 0:
		print("NOTE no stage %s" % options.stage)
		quit(2)
		return
	var stage: Dictionary = level.stages[index]
	var checkpoint := Stages.checkpoint_before(str(layout.key), level, index)
	var shots := Shots.new(str(layout.key), level, str(stage.id), checkpoint)
	await world.show_stage(stage)
	world.present_history(checkpoint)
	world.present(shots.snapshot(), true)
	var guard := 0
	while world.scenery_settling() and guard < 600:
		await process_frame
		guard += 1
	for _frame in range(8): await process_frame
	var views: Array = str(options.get("shots", "")).split(";", false) if options.has("shots") else ["%s:%s:%s:%s" % [options.get("name", "still"), options.look, options.get("size", "5.8"), options.get("pick", "")]]
	for shot: String in views:
		var parts := shot.split(":")
		var look := Array(parts[1].split(",")).map(func(v: String) -> float: return v.to_float())
		world.process_mode = Node.PROCESS_MODE_DISABLED
		world._follow_center = Vector3(look[0], look[1], look[2])
		world._follow_size = parts[2].to_float()
		world._frame_follow()
		for _frame in range(4): await process_frame
		await RenderingServer.frame_post_draw
		if parts.size() > 3:
			for spot: String in parts[3].split("~", false): _pick(world, spot)
		Kit.save(root.get_texture().get_image(), str(options.out), "%s.png" % parts[0])
	print("DONE")
	quit(0)

## Every mesh the ray through screen pixel `spot` ("x,y") crosses, nearest first.
func _pick(world: Node3D, spot: String) -> void:
	var xy := Array(spot.split(",")).map(func(v: String) -> float: return v.to_float())
	var camera: Camera3D = world.camera
	var origin: Vector3 = camera.project_ray_origin(Vector2(xy[0], xy[1]))
	var direction: Vector3 = camera.project_ray_normal(Vector2(xy[0], xy[1]))
	var hits: Array = []
	for node: Node in world.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null or not mesh_node.is_visible_in_tree(): continue
		var local := mesh_node.global_transform.affine_inverse()
		var hit: Variant = mesh_node.mesh.generate_triangle_mesh().intersect_ray(local * origin, (local.basis * direction).normalized())
		if hit == null or (hit as Dictionary).is_empty(): continue
		var at: Vector3 = mesh_node.global_transform * (hit as Dictionary).position
		var normal: Vector3 = (mesh_node.global_transform.basis * (hit as Dictionary).normal).normalized()
		hits.append([(at - origin).dot(direction), "%s/%s/%s" % [mesh_node.get_parent().get_parent().name, mesh_node.get_parent().name, mesh_node.name], at, normal])
	hits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	print("PICK %s" % spot)
	for hit: Array in hits.slice(0, 5):
		print("  %.4f m  %s  at %s  normal %s" % [hit[0] - hits[0][0], hit[1], hit[2], hit[3]])
