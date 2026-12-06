extends SceneTree
const Exploration = preload("res://presentation/camera_exploration.gd")
const World = preload("res://presentation/island_world.gd")
const HomeLayout = preload("res://presentation/home_layout.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Controls = preload("res://presentation/chapter_controls.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	await _test_gestures()
	await _test_worlds()
	_test_shake()
	print("AFTER YOU CAMERA EXPLORATION: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## The big-move shake (kit/big_change.gd, the one shared path): a soft kick
## as a heavy piece starts and a thump as it ends, strong as the piece is
## heavy, capped, seeded by the move alone, and never for a small piece. It
## sways the applied frame off the authored one like the pan, so restoring
## takes it off exactly.
func _test_shake() -> void:
	var Big = Exploration.BigChange
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 12.0
	root.add_child(camera)
	var authored := camera.transform
	var rig := _rig(camera)
	# Small pieces never shake: no heft entry, or under the least.
	for small: String in ["lever", "pad", "item", "stone", "selector", "raft", ""]:
		_check(Big.gain(small) == 0.0, "A %s never shakes the view" % small)
	_check(Big.gain("lift", "lift:nothing") == Big.gain("lift") and Big.gain("nothing", "lift:nothing") == 0.0, "A style with no entry takes its kind's heft, and a piece with neither is left out")
	# Heavier and bigger shake harder, and never past the cap.
	_check(Big.gain("drawbridge") > Big.gain("crossing") and Big.gain("lift", "lift:wheel") > Big.gain("lift", "lift:plain"), "A heavier piece shakes harder")
	_check(Big.gain("crossing", "", 6.0) > Big.gain("crossing", "", 1.0), "A longer piece shakes harder")
	_check(Big.gain("drawbridge", "", 99.0) == 1.0 and Big.gain("crossing", "", 99.0) <= 1.0, "The strength never passes the cap")
	var most := 0.0
	for index in 450:
		for seed: int in [0, 1, 2, 3, 6, 7, 99991, -5]:
			most = maxf(most, Big.kick(float(index) * 0.001, Big.KICK.end_seconds, 1.0, seed).length())
	_check(most > 0.0 and most <= float(Big.SHAKE.size) * 1.0001, "A full kick stays within the shake's size: %s" % most)
	_check(Big.kick(-0.01, 0.4, 1.0, 3) == Vector2.ZERO and Big.kick(0.4, 0.4, 1.0, 3) == Vector2.ZERO, "A kick is still before and after itself")
	# The same move is the same shake, from the move alone.
	_check(Big.seed_of("crossing", "bridge-a", 1) == Big.seed_of("crossing", "bridge-a", 1), "A move's seed repeats")
	_check(Big.seed_of("crossing", "bridge-a", 1) != Big.seed_of("crossing", "bridge-a", -1), "The other way is another seed")
	var seed := Big.seed_of("lift", "mill", 1)
	var live := Big.kick(0.07, 0.45, 0.8, seed)
	_check(live == Big.kick(0.07, 0.45, 0.8, seed) and live != Vector2.ZERO, "The same event gives the same kick every time")
	# The camera: a start kick now, a thump at the end, then still.
	var inactive := Exploration.new()
	inactive.manual = true
	inactive.camera = camera
	root.add_child(inactive)
	inactive.bump(1.0, seed, 1.0)
	_check(not inactive.shaking(), "A view that is not exploring (an ending, a cutscene) takes no kick")
	inactive.queue_free()
	rig.bump(0.0, seed, 1.0)
	_check(not rig.shaking(), "A piece with no strength gives no kick")
	rig.bump(1.0, seed, 1.0)
	_check(rig.shaking(), "A heavy piece starting to move kicks the view")
	rig._shake_clock = 0.05
	rig.apply_frame()
	var start_sway := camera.position.distance_to(authored.origin)
	_check(start_sway > 0.0 and start_sway <= 12.0 * float(Big.SHAKE.size), "The start kick sways the view by a small share of its height: %s" % start_sway)
	rig.restore_frame()
	_check(camera.transform == authored, "Restoring the frame takes the shake off exactly")
	rig._shake_clock = 0.6
	rig.apply_frame()
	_check(camera.position == authored.origin, "Between the start and the thump the view is still")
	rig.restore_frame()
	rig._shake_clock = 1.05
	rig.apply_frame()
	_check(camera.position != authored.origin, "The thump kicks the view as the move ends")
	rig.restore_frame()
	rig._shake_clock = 1.0 + float(Big.KICK.end_seconds)
	rig.apply_frame()
	_check(not rig.shaking() and camera.position == authored.origin, "A spent shake leaves the view still")
	rig.restore_frame()
	# A very long move still thumps within END_MOST.
	rig._shake_clock = 10.0
	rig.bump(1.0, seed, 99.0)
	_check(rig._kick_start[(rig._kick_next + Big.SLOTS - 1) % Big.SLOTS] - rig._shake_clock <= Big.END_MOST + 0.001, "A very long move thumps no later than the longest wait")
	# Frame rate does not change the sway: only the time into it does.
	var slow := _rig(camera)
	var fast := _rig(camera)
	slow.bump(0.7, seed, 0.5)
	fast.bump(0.7, seed, 0.5)
	slow._shake_clock = 0.02
	for step in 20: fast._shake_clock += 0.001
	_check(absf(slow._sway().length() - fast._sway().length()) < 0.00001, "The sway depends on the time into it, not the frame rate")
	slow.queue_free()
	fast.queue_free()
	rig.queue_free()
	camera.queue_free()

## An exploring rig on `camera`, driven by hand.
func _rig(camera: Camera3D) -> Node:
	var rig := Exploration.new()
	rig.manual = true
	rig.camera = camera
	rig.active = func() -> bool: return true
	root.add_child(rig)
	return rig

func _event(rig: Node, index: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	rig.handle_event(event)

func _drag(rig: Node, index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	rig.handle_event(event)

func _test_gestures() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var ui := Controls.new()
	ui.settings = {"left_handed": true}
	viewport.add_child(ui)
	ui.show_play()
	var photo := Panel.new()
	photo.position = Vector2(700, 220)
	photo.size = Vector2(72, 96)
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo.set_meta("player_slot", "p0")
	ui.hud.add_child(photo)
	var rig := Exploration.new()
	rig.manual = true
	rig.allowed = func(point: Vector2) -> bool: return not Exploration.ui_blocks(ui, point)
	viewport.add_child(rig)
	await process_frame
	await process_frame
	for control: Control in [ui.stick, ui.action_button, ui.pause_button, photo]:
		rig.reset_view()
		_event(rig, 0, control.get_global_rect().get_center(), true)
		_event(rig, 1, Vector2(560, 350), true)
		_drag(rig, 1, Vector2(620, 400))
		_check(rig.touches.size() == 1 and rig.zoom_ratio == 1.0 and rig.pan == Vector2.ZERO, "UI-origin fingers never join a world gesture, including left-handed controls and photos")
	rig.reset_view()
	_event(rig, 0, Vector2(450, 350), true)
	_drag(rig, 0, Vector2(450, 400))
	_check(rig.pan == Vector2.ZERO, "A single touch never pans")
	_event(rig, 1, Vector2(550, 400), true)
	_drag(rig, 0, Vector2(450, 460))
	_drag(rig, 1, Vector2(550, 460))
	_check(rig.pan.y > 0.0, "Two eligible fingers pan together")
	var previous_zoom: float = rig.zoom_ratio
	_drag(rig, 1, Vector2(650, 460))
	_check(rig.zoom_ratio < previous_zoom, "Spreading eligible fingers zooms in")
	_event(rig, 9, Vector2(600, 400), true)
	_event(rig, 9, Vector2(600, 400), false)
	_check(rig.touches.size() == 2, "An ignored third finger cannot break the tracked pair")
	var pan_before: Vector2 = rig.pan
	var zoom_before: float = rig.zoom_ratio
	rig.advance(20.0, false)
	_check(rig.pan == pan_before and rig.zoom_ratio == zoom_before, "An active gesture cannot time out")
	_event(rig, 0, Vector2.ZERO, false)
	_event(rig, 1, Vector2.ZERO, false)
	rig.advance(4.9, false)
	_check(rig.pan == pan_before, "Return waits five full seconds after release")
	rig.advance(0.45, false)
	_check(rig.pan.length() > 0 and rig.pan.length() < pan_before.length(), "Return eases toward the authored view")
	rig.advance(0.36, false)
	_check(rig.pan.is_zero_approx() and is_equal_approx(rig.zoom_ratio, 1.0), "Return completes after seven tenths of a second")
	rig.pan_pixels(Vector2(100000, -100000))
	rig.zoom(0.00001)
	_check(rig.pan.abs() == rig.maximum_pan and rig.zoom_ratio == rig.minimum_zoom, "Pan and zoom are bounded")
	rig.advance(5.0, true)
	_check(rig.pan == Vector2.ZERO and rig.zoom_ratio == 1.0, "Reduced Motion returns without animated travel")
	rig.auto_return = false
	rig.pan_pixels(Vector2(80, 50))
	pan_before = rig.pan
	rig.advance(60.0, false)
	_check(rig.pan == pan_before, "Home-style exploration persists until Reset view")
	var mouse := InputEventMouseButton.new()
	mouse.position = Vector2(500, 400)
	mouse.button_index = MOUSE_BUTTON_RIGHT
	mouse.pressed = true
	rig.handle_event(mouse)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(560, 430)
	rig.handle_event(motion)
	_check(rig.pan != pan_before, "Desktop drag pans")
	rig._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(rig.touches.is_empty() and rig._mouse_button == 0, "Focus loss cancels both input families")
	rig._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	rig.reset_view()
	mouse.button_index = MOUSE_BUTTON_WHEEL_UP
	mouse.device = -1
	rig.handle_event(mouse)
	_check(rig.zoom_ratio == 1.0, "Synthetic mouse input cannot duplicate a native touch gesture")
	ui.overlay.show()
	_check(Exploration.ui_blocks(ui, Vector2(500, 400)), "A modal overlay owns the whole view")
	viewport.free()
	await process_frame

func _test_worlds() -> void:
	var cases := [
		[World, HomeLayout.LEVEL],
		[Registry.world_script(Registry.FIRST_STEPS), Registry.definition(Registry.FIRST_STEPS)],
		[Registry.world_script(Registry.RELAY), Registry.definition(Registry.RELAY)],
		[Registry.world_script(Registry.LIGHTHOUSE), Registry.definition(Registry.LIGHTHOUSE)]
	]
	for entry: Array in cases:
		var viewport := SubViewport.new()
		viewport.size = Vector2i(1600, 720)
		root.add_child(viewport)
		var world: Node3D = entry[0].new()
		viewport.add_child(world)
		world.home_view = false
		world.load_level(entry[1])
		var enabled := [true]
		world.configure_camera_exploration(func() -> bool: return enabled[0], func(_point: Vector2) -> bool: return true)
		world.set_process(false)
		var rig: Node = world.camera_exploration
		rig.set_process(false)
		world._process(0.0)
		var base_transform: Transform3D = world.camera.transform
		var base_size: float = world.camera.size
		var base_h: float = world.camera.h_offset
		var base_v: float = world.camera.v_offset
		var definition := JSON.stringify(world.current_level)
		rig.zoom(0.65)
		rig.pan_pixels(Vector2(100, 70))
		rig._process(0.0)
		var explored_transform: Transform3D = world.camera.transform
		var explored_size: float = world.camera.size
		_check(explored_transform.basis == base_transform.basis and explored_transform.origin != base_transform.origin, "Every world's exploration translates without rotating its authored camera")
		_check(is_equal_approx(explored_size, base_size * 0.65), "Zoom composes after the actual chapter frame")
		for _frame in range(120):
			world._process(0.0)
			rig._process(0.0)
		_check(world.camera.transform.is_equal_approx(explored_transform) and is_equal_approx(world.camera.size, explored_size), "Repeated presentation frames cannot accumulate camera drift")
		# This deliberately has no running simulation: completed worlds still return.
		for _frame in range(60):
			world._process(0.0)
			rig._process(0.1)
		_check(world.camera.transform.is_equal_approx(base_transform) and is_equal_approx(world.camera.size, base_size), "A frozen completed world still returns to its authored view")
		_check(world.camera.h_offset == base_h and world.camera.v_offset == base_v and JSON.stringify(world.current_level) == definition, "Authored offsets and definitions remain unchanged")
		rig.zoom(0.7)
		rig.pan_pixels(Vector2(-90, 40))
		rig._process(0.0)
		world.reset_camera_exploration()
		_check(world.camera.transform.is_equal_approx(base_transform) and rig.pan == Vector2.ZERO and rig.zoom_ratio == 1.0, "Transitions restore the base camera and discard gestures")
		_event(rig, 0, Vector2(450, 350), true)
		enabled[0] = false
		rig._process(0.0)
		_check(rig.touches.is_empty(), "Opening an owning dialog cancels tracked fingers")
		viewport.free()
		await process_frame
