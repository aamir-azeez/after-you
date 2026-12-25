extends SceneTree













var view: SubViewport
var size := Vector2i(2400, 1080)
var base := Vector2i(1600, 720)
var out_dir := "."
var cache: Dictionary = {}
var keep: Array = []
var _spec: Dictionary = {}
var _baseline: Array = []
var _last_load := ""
var _snapshots: Variant = null

var _stall_ms := 600000
var _beat := 0

func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--spec="):
			_spec = JSON.parse_string(FileAccess.get_file_as_string(argument.trim_prefix("--spec=")))
	_beat = Time.get_ticks_msec()
	_run.call_deferred()

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() - _beat > _stall_ms:
		print("NOTE stalled for %d s (see the .err log for a SCRIPT ERROR)" % (_stall_ms / 1000))
		quit(3)
	return false

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("NOTE capture needs a rendered run")
		quit(2)
		return
	if _spec.is_empty():
		print("NOTE no --spec")
		quit(2)
		return
	out_dir = str(_spec.out)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var badge := root.get_node_or_null("VersionBadge")
	if badge != null: badge.visible = false
	if ResourceLoader.exists("res://presentation/kit/pip_snapshots.gd"): _snapshots = load("res://presentation/kit/pip_snapshots.gd")
	for shot: Dictionary in _spec.shots:
		var started := Time.get_ticks_msec()
		_beat = started
		_stall_ms = int(shot.get("stall_seconds", 120)) * 1000
		var preset_path := "res://_capture/presets/%s.gd" % str(shot.load).replace("-", "_")
		if not ResourceLoader.exists(preset_path):
			print("NOTE %s: no preset %s" % [shot.name, shot.load])
			continue
		if str(shot.load) != _last_load: _drop_cache()
		_last_load = str(shot.load)
		_stage(_size_of(str(shot.get("size", "2400x1080"))), shot)
		var source: Variant = load(preset_path)
		if not source is GDScript or not (source as GDScript).can_instantiate():
			print("NOTE %s: preset %s does not compile (see the .err log)" % [shot.name, shot.load])
			continue
		var preset: RefCounted = source.new()
		await preset.run(self, shot)
		await _tidy()
		print("SHOT %s %d ms" % [shot.name, Time.get_ticks_msec() - started])
	_drop_cache()
	for _i in range(4): await process_frame
	print("DONE")
	quit(0)

static func _size_of(text: String) -> Vector2i:
	var parts := text.split("x")
	return Vector2i(int(parts[0]), int(parts[1]))




func _stage(wanted: Vector2i, shot: Dictionary) -> void:
	if _baseline.is_empty(): _baseline = root.get_children()
	if is_instance_valid(view) and view.size == wanted: return
	_drop_cache()
	if is_instance_valid(view): view.queue_free()
	size = wanted
	base = Vector2i(int(round(720.0 * size.x / size.y)), 720)
	view = SubViewport.new()
	view.name = "CaptureStage"
	view.size = size
	view.transparent_bg = false
	view.size_2d_override = base
	view.size_2d_override_stretch = true
	view.set("oversampling_override", float(size.y) / float(base.y))
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.handle_input_locally = true
	view.gui_embed_subwindows = true
	var msaa := {0: Viewport.MSAA_DISABLED, 2: Viewport.MSAA_2X, 4: Viewport.MSAA_4X, 8: Viewport.MSAA_8X}
	view.msaa_3d = msaa.get(int(shot.msaa), root.msaa_3d) if shot.has("msaa") else root.msaa_3d
	view.screen_space_aa = root.screen_space_aa
	view.use_debanding = root.use_debanding
	root.add_child(view)



func _tidy() -> void:
	for child: Node in view.get_children():
		if child not in keep: child.queue_free()
	for child: Node in root.get_children():

		if not keep.is_empty() and str(child.name).begins_with("CrossedItem_"): continue
		if child != view and child not in _baseline and child not in keep: child.queue_free()
	for _i in range(4): await process_frame

func _drop_cache() -> void:
	for node: Variant in keep:
		if is_instance_valid(node): (node as Node).queue_free()
	keep.clear()
	cache.clear()


func frames(n: int) -> void:
	for _i in range(n): await process_frame


func adopt(node: Node) -> Node:
	root.add_child(node)
	return node


func game_script(path: String) -> Variant:
	return load(path) if ResourceLoader.exists(path) else null



func save(name: String, settle: int = 20) -> void:
	_beat = Time.get_ticks_msec()
	var waited := 0
	while waited < 600 and (waited < settle or (_snapshots != null and _snapshots.pending() > 0)):
		await process_frame
		waited += 1
	if _spec.has("gpu"): await _gpu(name, _spec.gpu)
	await RenderingServer.frame_post_draw
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
	print("COST %s draws=%d prims=%d gpu_ms=%.3f cpu_ms=%.3f" % [name, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid()), RenderingServer.viewport_get_measured_render_time_cpu(view.get_viewport_rid())])
	var image := view.get_texture().get_image()
	var path := out_dir.path_join(name + ".png")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var error := image.save_png(path)
	if image.get_size() != size: print("NOTE %s is %s, wanted %s" % [name, image.get_size(), size])
	print("SAVED %s %dx%d %s" % [path, image.get_width(), image.get_height(), error_string(error)])





func _gpu(name: String, spec: Dictionary) -> void:
	var policy := root.get_node_or_null("FramePolicy")
	if policy != null and "enabled" in policy: policy.enabled = false
	Engine.max_fps = 0
	var rid := view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for _i in range(30): await process_frame
	var sky_env: Environment = null
	for node: Node in view.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (node as WorldEnvironment).environment
		if env != null and env.background_mode == Environment.BG_SKY: sky_env = env
	if spec.has("toggle"):
		await _gpu_toggle(name, spec)
		return
	var passes := ["as built"]
	if spec.get("sky_off", false) and sky_env != null: passes.append("sky off")
	for label: String in passes:
		if label == "sky off":
			sky_env.background_mode = Environment.BG_COLOR
			sky_env.background_color = Color(sky_env.sky.sky_material.get_shader_parameter("sky_color"))
			for _i in range(30): await process_frame
		var rounds: Array = []
		for _r in range(int(spec.get("rounds", 7))):
			var total := 0.0
			var count := int(spec.get("frames", 90))
			for _i in range(count):
				await RenderingServer.frame_post_draw
				total += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			rounds.append(total / count)
			_beat = Time.get_ticks_msec()
		var sorted := rounds.duplicate()
		sorted.sort()
		print("GPU %s|%s|median %.3f|rounds %s" % [name, label, sorted[sorted.size() / 2], ",".join(rounds.map(func(v: float) -> String: return "%.3f" % v))])
		if label == "sky off":
			sky_env.background_mode = Environment.BG_SKY
			for _i in range(10): await process_frame





func _gpu_toggle(name: String, spec: Dictionary) -> void:
	var rid := view.get_viewport_rid()
	var nodes := view.find_children(str(spec.toggle), "", true, false)
	if nodes.is_empty():
		print("NOTE %s: no %s to toggle" % [name, spec.toggle])
		return
	var shown: Array = []
	var hidden: Array = []
	var diffs: Array = []
	for r in range(int(spec.get("rounds", 9))):
		var pair := {}
		for on: bool in ([true, false] if r % 2 == 0 else [false, true]):
			for node: Node in nodes: (node as Node3D).visible = on
			for _i in range(10): await RenderingServer.frame_post_draw
			var total := 0.0
			var count := int(spec.get("frames", 90))
			for _i in range(count):
				await RenderingServer.frame_post_draw
				total += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			pair[on] = total / count
		shown.append(pair[true])
		hidden.append(pair[false])
		diffs.append(pair[true] - pair[false])
		_beat = Time.get_ticks_msec()
	for node: Node in nodes: (node as Node3D).visible = true
	for _i in range(4): await process_frame
	var med := func(values: Array) -> float:
		var sorted := values.duplicate()
		sorted.sort()
		return sorted[sorted.size() / 2]
	print("GPU %s|shown|median %.3f|hidden median %.3f|%s alone median %.3f|diffs %s" % [name, med.call(shown), med.call(hidden), spec.toggle, med.call(diffs), ",".join(diffs.map(func(v: float) -> String: return "%.3f" % v))])


func settle_world(world: Node) -> void:
	for _i in range(40): await process_frame
	var guard := 0
	while world.has_method("scenery_folding") and world.scenery_folding() and guard < 600:
		await process_frame
		guard += 1
	for _i in range(20): await process_frame





func closeup(world: Node3D, at: Vector3, zoom: float, name: String, look: Dictionary = {}) -> void:
	var camera: Camera3D = world.get_viewport().get_camera_3d()
	var mode := world.process_mode
	world.process_mode = Node.PROCESS_MODE_DISABLED
	var was_size := camera.size
	var was_at := camera.global_position
	var was_basis := camera.global_transform.basis
	var forward := -camera.global_transform.basis.z
	if not look.is_empty():
		var turned := Basis(Vector3.UP, deg_to_rad(float(look.get("yaw", 0)))) * Basis(Vector3.RIGHT, -deg_to_rad(float(look.get("pitch", 35))))
		camera.global_transform = Transform3D(turned, camera.global_position)
		forward = -turned.z
	camera.size = was_size * zoom
	var terrain: Variant = world.get("terrain")
	var target: Vector3 = (terrain as Node3D).to_global(at) if terrain is Node3D else at

	camera.global_position = target - forward * float(look.get("distance", 30.0))
	await frames(4)
	await save(name, 0)
	camera.size = was_size
	camera.global_transform = Transform3D(was_basis, was_at)
	world.process_mode = mode


func hold(camera: Camera3D, centre: Vector3) -> void:
	var forward := -camera.global_basis.z
	var hit := camera.global_position + forward * ((centre.y - camera.global_position.y) / forward.y)
	camera.global_position += centre - hit


func dump(label: String, node: Node) -> void:
	for child: Node in node.find_children("*", "Control", true, false):
		var c := child as Control
		if not c.is_visible_in_tree(): continue
		if c is Button and not (c as Button).text.is_empty(): print("DUMP %s BUTTON %s \"%s\" %s" % [label, c.name, (c as Button).text, c.get_global_rect()])
		elif c is Label and not (c as Label).text.is_empty(): print("DUMP %s LABEL %s \"%s\" %s" % [label, c.name, (c as Label).text.left(70), c.get_global_rect()])



static func clip_times(field: Variant, duration: float) -> Array:
	var spec: Dictionary = field if field is Dictionary else {}
	if spec.has("times"):
		var listed: Array = []
		for value: Variant in spec.times: listed.append(float(value))
		listed.sort()
		return listed
	var every := maxf(float(spec.get("every", 0.25)), 1.0 / 60.0)
	var to := float(spec.get("to", duration))
	var times: Array = []
	var t := float(spec.get("from", 0.0))
	while t < to - 0.0001:
		times.append(t)
		t += every
	times.append(to)
	return times







func clip(name: String, times: Array, step: Callable, settle: int = 2, probe: Callable = Callable()) -> void:
	var frames_out: Array = []


	var tracer: RefCounted = null
	if _spec.get("trace", true) and ResourceLoader.exists("res://_capture/trace.gd"):
		tracer = (load("res://_capture/trace.gd") as GDScript).new()
		tracer.begin(view, out_dir.path_join(name).path_join("trace.jsonl"))
	for index in range(times.size()):
		await step.call(float(times[index]))
		var frame := "%s/f%03d" % [name, index]
		await save(frame, settle)
		frames_out.append(frame.get_file() + ".png")
		if tracer != null: tracer.record(index, float(times[index]), probe.call(float(times[index])) if probe.is_valid() else {})
	if tracer != null: tracer.finish()
	var info := FileAccess.open(out_dir.path_join(name).path_join("clip.json"), FileAccess.WRITE)
	info.store_string(JSON.stringify({"name": name, "times": times, "frames": frames_out}))
	info.close()
	print("CLIP %s %d frames" % [out_dir.path_join(name), times.size()])



func fixture(key: String, name: String) -> Dictionary:
	var golden: Variant = game_script("res://tests/golden_support.gd")
	if golden == null: return {}
	var prefixes: Dictionary = golden.fixture_prefixes(key)
	if prefixes.is_empty(): return {}
	var prefix: String = prefixes.chapter if name == "initial-checkpoint" else prefixes.stages
	return golden.fixture(prefix + name + ".json")
