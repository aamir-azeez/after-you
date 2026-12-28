extends SceneTree
## The close follow camera a level asks for in its dressing
## ("camera": {"follow": {...}}, island_world._follow_data). For every chapter
## with it, a later turn is replayed through the engine over its memory, with
## the live pip waiting (show_memory_wait) so the camera follows the memory's
## pip: on the stage where that pip climbs highest (on a flat level, where it
## walks farthest), the view keeps the level's angle (camera_from) every frame,
## rises with the pip as the data's "lift" says, follows it across and in
## depth, and settles on it. A scrolling chapter
## without the field keeps the game's own angle and sizes.
const Registry = preload("res://services/chapter_registry.gd")
const ChapterWitness = preload("res://tests/chapter_witness.gd")
const ViewFit = preload("res://presentation/kit/view_fit.gd")
const DressingCatalog = preload("res://content/dressing/catalog.gd")
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

## [part, parts]: this suite replays every parts-th followed chapter from part
## (and part 0 the plain one), so each part fits the CI time: one followed
## chapter's replay is 30 to 45 s (test_follow_camera_2.gd and _3 replay the others).
func _part() -> Array:
	return [0, 3]

func _run() -> void:
	var part := int(_part()[0])
	var parts := int(_part()[1])
	var followed := 0
	var mine := 0
	var plain := 0
	for key: String in Registry.keys():
		var probe: Node3D = Registry.world_script(key).new()
		var scrolls: bool = probe._uses_scrolling_camera()
		probe.free()
		if not scrolls: continue
		var data: Dictionary = _follow_data(key)
		if data.is_empty():
			if plain == 0 and part == 0:
				var plain_started := Time.get_ticks_msec()
				await _plain(key)
				print("follow camera plain %s %d ms" % [key, Time.get_ticks_msec() - plain_started])
			plain += 1
			continue
		followed += 1
		if (followed - 1) % parts != part: continue
		mine += 1
		var started := Time.get_ticks_msec()
		await _replay(key, data)
		print("follow camera %s %d ms" % [key, Time.get_ticks_msec() - started])
	_check(mine > 0 and plain > 0, "There are chapters with and without follow data to check (%d of %d, %d)" % [mine, followed, plain])
	print("FOLLOW CAMERA: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _follow_data(key: String) -> Dictionary:
	var camera: Variant = DressingCatalog.for_key(key).get("camera", {})
	return camera.get("follow", {}) if camera is Dictionary else {}

func _world(key: String) -> Node3D:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(2400, 1080)
	root.add_child(viewport)
	var world: Node3D = Registry.world_script(key).new()
	viewport.add_child(world)
	world.set_process(false)
	world.camera_exploration.set_process(false)
	world.configure_camera_exploration(func(): return true, func(_point): return true)
	world.load_level(Registry.definition(key))
	return world

## A chapter without the field: the game's own angle and sizes.
func _plain(key: String) -> void:
	var world := _world(key)
	var level := Registry.definition(key)
	var sim: RefCounted = Registry.simulation_script(key).new()
	Registry.reset_simulation(sim, key, level, str(level.stages[0].id), Registry.initial_checkpoint(key), {}, "a")
	world.present(sim.snapshot(), true)
	_check(world.camera_from() == ViewFit.CAMERA_FROM and world._scroll_size() == world.SCROLL_SIZE and world._scroll_done_size() == world.SCROLL_DONE_SIZE, "%s keeps the game's own angle and sizes" % key)
	_check((world.camera.position - world._follow_center).is_equal_approx(ViewFit.CAMERA_FROM), "%s looks from the game's own angle" % key)
	world.get_parent().free()
	await process_frame

func _replay(key: String, data: Dictionary) -> void:
	var evidence := ChapterWitness.play(key, ChapterWitness.routes(key))
	_check(evidence.error.is_empty(), "%s: its witness plays: %s" % [key, evidence.error])
	if not evidence.error.is_empty(): return
	var level: Dictionary = evidence.definition
	# The stage whose second turn's memory climbs most, else walks farthest
	# (the engine alone).
	var best := -1
	var best_rise := 0
	var best_walk := 0
	for index in range(level.stages.size()):
		var moved := _memory_moves(key, level, index, evidence, Callable())
		if moved[0] > best_rise or (best_rise == 0 and moved[0] == 0 and moved[1] > best_walk):
			best_rise = moved[0]
			best_walk = moved[1]
			best = index
	_check(best >= 0 and (best_rise >= 100 or best_walk >= 300), "%s: some stage's memory climbs a tier or walks across (%d cm up, %d cm across)" % [key, best_rise, best_walk])
	if best < 0: return
	var world := _world(key)
	# This measures the follow framing alone; a big move's kick sways it by design.
	world.big_change_shake = false
	var lift := clampf(float(data.get("lift", 0.0)), 0.0, 1.0)
	var from: Vector3 = world.camera_from()
	_check(from == ViewFit.camera_from(world.dressing) and (from != ViewFit.CAMERA_FROM) == data.has("from"), "%s: the level's own angle only when its data sets one" % key)
	var seen := {"angle": true, "low": INF, "high": -INF, "left": INF, "right": -INF, "lag": 0.0}
	var memory := str(level.stages[best].first_player_slot)
	_memory_moves(key, level, best, evidence, func(state: Dictionary, live: String) -> void:
		world.present(state)
		world.show_memory_wait(live, memory)
		for _frame in range(2):
			world._process(1.0 / 60.0)
			world.camera_exploration._process(1.0 / 60.0)
			seen.angle = seen.angle and (world.camera.position - world._follow_center).is_equal_approx(from)
			var center: Vector3 = world._follow_center
			seen.low = minf(seen.low, center.y)
			seen.high = maxf(seen.high, center.y)
			seen.left = minf(seen.left, center.x)
			seen.right = maxf(seen.right, center.x))
	for _frame in range(120):
		world._process(1.0 / 60.0)
		world.camera_exploration._process(1.0 / 60.0)
	var stage_id := str(level.stages[best].id)
	var pip: Vector3 = world.actors[memory].position
	var limits: Array = world._follow_limits()
	var expected := Vector3(clampf(pip.x, limits[0].x, limits[1].x), pip.y * lift, clampf(pip.z, limits[0].y, limits[1].y))
	# A level that keeps more in view (a carried item's goal) moves off its pip only as far as that needs.
	# The same for the stage the memory finishes, which frames both pips.
	if world._completion_view or not world._kept_points().is_empty(): expected = world._follow_frame()[0]
	_check(seen.angle, "%s/%s: every frame looks from the level's angle" % [key, stage_id])
	_check(world.camera_focus == memory, "%s/%s: the camera follows the memory's pip while the live pip waits" % [key, stage_id])
	_check(world._follow_center.distance_to(expected) < 0.02, "%s/%s: the view settles on the memory's pip (%s, wants %s)" % [key, stage_id, world._follow_center, expected])
	_check(seen.high - seen.low >= 0.8 * lift * float(best_rise) / 100.0, "%s/%s: the view climbs with the pip (%.2f m for a %d cm climb)" % [key, stage_id, seen.high - seen.low, best_rise])
	_check(seen.right - seen.left >= 2.0, "%s/%s: the view follows the pip across (%.2f m)" % [key, stage_id, seen.right - seen.left])
	world.get_parent().free()
	await process_frame

## Replays stage `index`'s second turn over its first as the memory, calling
## `each` (snapshot, live slot) every tick; returns how far (cm) the memory's
## pip climbs above where it starts and how far across (x) it ranges.
func _memory_moves(key: String, level: Dictionary, index: int, evidence: Dictionary, each: Callable) -> Array:
	var turns: Array = evidence.pairs[index].turns
	if turns.size() < 2: return [0, 0]
	var stage: Dictionary = level.stages[index]
	var memory := str(stage.first_player_slot)
	var live := "p1" if memory == "p0" else "p0"
	var sim: RefCounted = Registry.simulation_script(key).new()
	if not Registry.reset_simulation(sim, key, level, str(stage.id), evidence.checkpoints[index], turns[0], "b", turns[1]): return [0, 0]
	var first: Dictionary = sim.snapshot().players[memory]
	var start := int(first.height)
	var top := start
	var left := int(first.x)
	var right := left
	for input: Dictionary in sim.expand_recording_inputs(turns[1]):
		var state: Dictionary = sim.step(input)
		var pip: Dictionary = state.players[memory]
		top = maxi(top, int(pip.height))
		left = mini(left, int(pip.x))
		right = maxi(right, int(pip.x))
		if each.is_valid(): each.call(state, live)
	return [top - start, right - left]

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
