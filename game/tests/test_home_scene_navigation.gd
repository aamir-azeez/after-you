extends SceneTree
## Use real scene changes without preloading Main or HomeStage: no test-held
## script reference may keep their session state alive across chapter scenes.
const LogWatch = preload("res://tests/log_watch.gd")
## Errors no return to Home may log: a store wired twice, a missing file read as damaged JSON.
const WATCHED := ["already connected", "Parse JSON failed"]
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _wait_for_scene(path: String) -> bool:
	# A chapter's opening card loads its scene and proves its save on workers
	# first, so wait by time as well as by frames.
	var deadline := Time.get_ticks_msec() + 20000
	var frame := 0
	while frame < 30 or Time.get_ticks_msec() < deadline:
		frame += 1
		await process_frame
		if is_instance_valid(current_scene) and current_scene.scene_file_path == path:
			await process_frame
			return true
	_check(false, "Scene navigation reaches " + path)
	return false

func _run() -> void:
	var watch: LogWatch = LogWatch.start(WATCHED)
	# Relay Isles is past First Steps: count every chapter as played.
	_check(preload("res://tests/unlock_fixture.gd").seed_played(), "Every chapter counts as played")
	change_scene_to_file("res://main.tscn")
	if await _wait_for_scene("res://main.tscn"):
		await _test_round_trip()
	_check_wired_once()
	for phrase: String in WATCHED:
		_check(watch.count(phrase) == 0, "Returning Home logs no '%s' error (%d)" % [phrase, watch.count(phrase)])
	watch.stop()
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		await process_frame
		await process_frame
	# Scene disposal stops audio on the mixer thread; allow its released playback
	# references to drain before terminating this deliberately short process.
	await create_timer(0.15).timeout
	print("AFTER YOU HOME SCENE NAVIGATION: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _test_round_trip() -> void:
	var app: Node = current_scene
	var stage: Control = app.overlay.get_child(0)
	stage.set_process(false)
	var default_size: float = stage.DEFAULT_SIZE
	_check(stage.zoom_target == default_size and stage._exploration.pan == Vector2.ZERO,
		"A fresh app process starts with the authored home view")
	var spirit_point: Vector2 = app.world.camera.unproject_position(app.world.actors.a.to_global(Vector3(0, 0.55, 0)))
	_touch(0, spirit_point, true)
	_touch(0, spirit_point, false)
	_check(app.world.actors.a.is_happy() and app.world.actors.b.is_happy() and stage._greeting_left > 0.0,
		"A dispatched tap on a home spirit starts the shared greeting")
	for frame in range(120): stage._process(1.0 / 60.0)
	_check(not app.world.actors.a.is_happy() and stage._greeting_left == 0.0, "The home greeting finishes before later gestures")
	var center: Vector2 = stage._stage_rect().get_center()
	var left := center - Vector2(60, 0)
	var right := center + Vector2(60, 0)
	_touch(0, left, true)
	_touch(1, right, true)
	_drag(0, left, left + Vector2(10, 35))
	_drag(1, right, right + Vector2(70, 35))
	# Intentionally leave fingers down: navigation must retain framing alone.
	for frame in range(180): stage._process(1.0 / 60.0)
	var zoom: float = stage.zoom_target
	var pan: Vector2 = stage._exploration.pan
	var retained_frame: Transform3D = app.world.camera.global_transform
	var size: float = app.world.camera.size
	var offsets := Vector2(app.world.camera.h_offset, app.world.camera.v_offset)
	_check(zoom < default_size and not pan.is_zero_approx(),
		"Dispatched viewport gestures establish a non-default home view")
	var old_app: WeakRef = weakref(app)
	var old_world: WeakRef = weakref(app.world)
	var old_stage: WeakRef = weakref(stage)
	# Leave mid-greeting: nothing may keep the old scene alive.
	stage._greet()
	_check(app.world.actors.a.is_happy(), "A greeting is active when the chapter opens")
	app.journey_flow.open_solo_chapter("relay-isles@3")
	app = null
	stage = null
	if not await _wait_for_scene("res://relay_isles_v3.tscn"): return
	# Main's nodes are freed a slice a frame after the change (services/screen_switch.gd).
	for frame in range(120):
		if old_world.get_ref() == null and old_stage.get_ref() == null: break
		await process_frame
	_check(old_app.get_ref() == null and old_world.get_ref() == null and old_stage.get_ref() == null,
		"Opening the chapter frees the actual prior Main, World and HomeStage")
	var chapter: Node = current_scene
	# The chapter frames its camera at the end of its staged build: read it then.
	var deadline := Time.get_ticks_msec() + 20000
	while chapter._world_building and Time.get_ticks_msec() < deadline:
		await process_frame
	if chapter._world_building:
		_check(false, "The chapter finishes building")
		return
	# The ready card frames closer on the spirits, keeping the offsets the
	# world's own framing gives its camera: framing it again keeps them.
	var camera: Camera3D = chapter.world.camera
	var framed := Vector2(camera.h_offset, camera.v_offset)
	chapter.world._frame_camera()
	_check(chapter.world.camera_exploration.pan == Vector2.ZERO and chapter.world.camera_exploration.zoom_ratio == 1.0
		and Vector2(camera.h_offset, camera.v_offset).distance_to(framed) < 0.01,
		"The chapter starts with its authored camera instead of inherited home exploration")
	camera = null
	var old_chapter: WeakRef = weakref(chapter)
	chapter._leave(false, true)
	chapter = null
	if not await _wait_for_scene("res://main.tscn"): return
	_check(old_chapter.get_ref() == null, "Returning home frees the chapter scene")
	app = current_scene
	stage = app.overlay.get_child(0)
	stage.set_process(false)
	stage._process(0.0)
	_check(is_equal_approx(stage.zoom_target, zoom) and stage._exploration.pan.is_equal_approx(pan)
		and stage._touches.is_empty(), "A newly loaded Main retains home framing without captured fingers")
	_check(app.world.camera.global_transform.is_equal_approx(retained_frame) and is_equal_approx(app.world.camera.size, size)
		and Vector2(app.world.camera.h_offset, app.world.camera.v_offset).is_equal_approx(offsets),
		"Chapter return composes retained exploration exactly once on the new authored camera")
	stage._reset.pressed.emit()
	for tick in range(180): stage._process(1.0 / 60.0)
	app.journey_flow.open_solo_chapter("relay-isles@3")
	app = null
	stage = null
	if not await _wait_for_scene("res://relay_isles_v3.tscn"): return
	current_scene._leave(false, true)
	if not await _wait_for_scene("res://main.tscn"): return
	stage = current_scene.overlay.get_child(0)
	_check(stage.zoom_target == default_size and stage._exploration.pan == Vector2.ZERO and not stage._reset.visible,
		"Reset view remains reset after another complete chapter round trip")

## Each return Home built a new Main over the same shared stores: an item
## bloom's item still reaches the wardrobe through exactly one connection.
func _check_wired_once() -> void:
	var wardrobe: RefCounted = load("res://services/wardrobe.gd").shared()
	var drops: Array = load("res://services/pollen_wallet.gd").shared().item_dropped.get_connections()
	_check(drops.size() == 1 and drops[0].callable == Callable(wardrobe, "note_drop"),
		"Item drops reach the wardrobe through one connection after returning Home: %d" % drops.size())

func _touch(index: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)

func _drag(index: int, before: Vector2, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	event.relative = point - before
	root.push_input(event, true)
