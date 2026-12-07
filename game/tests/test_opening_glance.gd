extends SceneTree
## The opening glance at the goal (cooperative_world.gd glance_at_goal, started
## by relay_preview.gd _glance_at_goal), checked once for every stage of every
## latest open version, on the world's own camera:
## - a pip's first turn of a stage (turn 1 and turn 2) glances exactly where
##   its goal starts out of view, and the nearest end spot is what it looks at;
## - turn 3 and later never glance, nor does a retry or Reduce motion;
## - any key press ends it at once, and no tick passes while it runs, so the
##   turn's clock is the same with it or without.
const Registry = preload("res://services/chapter_registry.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const Journey = preload("res://services/relay_journey.gd")
const GoalBeacon = preload("res://presentation/kit/goal_beacon.gd")
const Stages = preload("res://tests/level_tools/level_stages.gd")
var checks := 0
var failures := 0
var directory := ""
var glances: Array[String] = []
var quiet: Array[String] = []
## The first chapter whose first stage glances on its first turn.
var screen_key := ""

## A stand-in journey that only names the turn (open_turns()).
class Turns extends RefCounted:
	var turn := 1
	func open_turns() -> Dictionary: return {"turn": turn}

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(2340, 1080)
	directory = "user://opening-glance-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(directory)
	var open := _latest_open()
	_check(open.size() >= 3 and "long-way-home@3" in open and "conservatory@2" in open, "Every latest open version is walked: %s" % [open])
	for key: String in open: await _walk(key)
	print("OPENING GLANCE plays at: %s" % [glances])
	print("OPENING GLANCE stays off at: %s" % [quiet])
	_check(not glances.is_empty(), "the glance plays on at least one stage's first turn")
	_check(not screen_key.is_empty(), "a chapter's first stage glances on its first turn (the real screen is checked on it)")
	if not screen_key.is_empty(): await _screen(screen_key)
	for filename: String in DirAccess.get_files_at(directory): DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	print("OPENING GLANCE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Each open chapter's highest registered version.
func _latest_open() -> Array[String]:
	var best: Dictionary = {}
	for key: String in Registry.keys():
		if not OpenTurns.pinned(Registry.definition(key)): continue
		var base := key.get_slice("@", 0)
		if not best.has(base) or int(key.get_slice("@", 1)) > int(str(best[base]).get_slice("@", 1)): best[base] = key
	var found: Array[String] = []
	for key: String in best.values(): found.append(key)
	return found

## Every stage of `key` that opens from a known checkpoint, both pips' first turns.
func _walk(key: String) -> void:
	var level := Registry.definition(key)
	var world: Node3D = Registry.world_script(key).new()
	root.add_child(world)
	world.set_process(false)
	await world.load_level(level)
	if not world.has_method("glance_at_goal"):
		world.free()
		return
	var simulation: Script = Registry.simulation_script(key)
	for item: Dictionary in Stages.stages(key, level):
		var stage: Dictionary = item.stage
		var opening: Dictionary = item.opening
		if opening.is_empty(): continue
		var first: RefCounted = simulation.new()
		var started: bool = first.reset(level, str(stage.id), opening, {}, "a")
		_check(started, "%s %s: the first turn starts (%s)" % [key, stage.id, first.error])
		if not started: continue
		var second: RefCounted = simulation.new()
		for _tick in range(5): first.step({})
		var chained: bool = second.reset(level, str(stage.id), opening, first.export_recording(), "b")
		_check(chained, "%s %s: the second turn starts over it (%s)" % [key, stage.id, second.error])
		for pair: Array in [["a", null], ["b", second]]:
			var live: RefCounted = pair[1]
			if live == null:
				live = simulation.new()
				live.reset(level, str(stage.id), opening, {}, "a")
			world.set_goal_beacon_live(true)
			world.present_history(opening)
			world.present(live.snapshot(), true)
			world._frame_camera()
			var label := "%s %s turn %s" % [key, stage.id, "1" if pair[0] == "a" else "2"]
			var beacon: GoalBeacon = world._goal_beacon
			if not _check(is_instance_valid(beacon), "%s: the stage has its end spots" % label): continue
			var out := _goal_off_screen(world, beacon)
			var length: float = world.glance_at_goal()
			_check((length > 0.0) == out, "%s: the glance plays only with the goal out of view (goal %s, glance %s)" % [label, "out" if out else "in view", length])
			_check(world.glancing() == (length > 0.0), "%s: the world says it is glancing exactly while it plays" % label)
			if length > 0.0:
				_check(is_equal_approx(length, world.GLANCE_TO + world.GLANCE_BACK), "%s: it keeps its length" % label)
				glances.append(label)
				if int(item.index) == 0 and pair[0] == "a" and screen_key.is_empty(): screen_key = key
			else:
				quiet.append(label)
			world.end_glance()
			_check(not world.glancing(), "%s: end_glance ends it at once" % label)
	world.free()
	await process_frame

## Whether every spot the glance would look at is out of view, worked out from
## the beacon's spot data and the camera alone.
func _goal_off_screen(world: Node3D, beacon: GoalBeacon) -> bool:
	if not world._uses_scrolling_camera(): return false
	var role := beacon.glance_role()
	var view: Rect2 = world.camera.get_viewport().get_visible_rect().grow(-GoalBeacon.ON_SCREEN_MARGIN)
	for index in range(beacon._spots[role].size()):
		var lamp: Vector3 = (beacon._beacons[role][index].root as Node3D).global_position + Vector3(0, GoalBeacon.MAST_HEIGHT, 0)
		if view.has_point(world.camera.unproject_position(lamp)): return false
	return true

## The real screen on `key`: the glance starts with the first turn, holds the
## clock, and a key press ends it; turn 3 and a retry never start it.
func _screen(key: String) -> void:
	var journal := Journey.new(directory.path_join("%s.json" % key.replace("@", "-")), null, key)
	journal.load_data()
	var screen: Node = load(Registry.solo_scene(key)).instantiate()
	screen.journey = journal
	screen.settings = {"sound": false, "haptics": false, "reduced_motion": false, "assistance": true}
	root.add_child(screen)
	screen.set_physics_process(false)
	await process_frame
	while screen._world_building or screen._journal_loader != null or screen.mode != "ready": await process_frame
	screen.set_process(false)
	screen.world.set_process(false)
	screen._begin()
	# The world's own frames are off here, so frame the camera on the spirit as they would, and start the glance again.
	screen._end_glance()
	screen.world._frame_camera()
	screen._glance_at_goal()
	_check(screen.mode == "play" and screen._glancing and screen.world.glancing(), "%s: the first turn starts with the glance" % key)
	var tick := int(screen.sim.tick)
	for _frame in range(40): screen._physics_process(1.0 / 30.0)
	_check(int(screen.sim.tick) == tick and screen._glancing, "%s: no tick passes while it plays (tick %d)" % [key, int(screen.sim.tick)])
	var press := InputEventKey.new()
	press.keycode = KEY_SPACE
	press.pressed = true
	screen._input(press)
	_check(not screen._glancing and not screen.world.glancing(), "%s: a key press ends it at once" % key)
	screen._physics_process(1.0 / 30.0)
	_check(int(screen.sim.tick) == tick + 1, "%s: the turn's clock starts at the press, none lost (tick %d)" % [key, int(screen.sim.tick)])
	# Which turns glance: each pip's first, never a later one or a retry.
	var real: RefCounted = screen.journey
	var stand_in := Turns.new()
	screen.journey = stand_in
	for turn in [1, 2, 3, 4]:
		stand_in.turn = turn
		screen.world.end_glance()
		screen._live_tries = 1
		screen._glance_at_goal()
		_check(screen._glancing == (turn <= 2), "%s: turn %d %s" % [key, turn, "glances" if turn <= 2 else "never glances"])
		screen._end_glance()
	stand_in.turn = 1
	screen._live_tries = 2
	screen._glance_at_goal()
	_check(not screen._glancing, "%s: a retry never glances" % key)
	screen._live_tries = 1
	screen.settings["reduced_motion"] = true
	screen._glance_at_goal()
	_check(not screen._glancing, "%s: Reduce motion never shows it" % key)
	screen.settings["reduced_motion"] = false
	screen.journey = real
	root.remove_child(screen)
	screen.free()
	await process_frame

func _check(okay: bool, label: String) -> bool:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
	return okay
