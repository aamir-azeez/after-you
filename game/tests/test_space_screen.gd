extends SceneTree
## Every space level on the real play screen: its Jump button shows and jumps, full hands say why they can't, the drawn pip
## rises off the shadow that marks where it lands, everything solid is drawn where the simulation has it, its whole ROUTE is
## drawn to the end, and it stays inside the draw budget. SPACE_LEVEL=3 in the environment opens slot 3 only.
const Levels = preload("res://tests/test_space_levels.gd")
const Space = preload("res://content/space/levels.gd")
const Kit = preload("res://content/space/kit.gd")
const Adrift = preload("res://content/space/adrift.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Witness = preload("res://tests/chapter_witness.gd")
const Play = preload("res://tests/space/play.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const RecordingPrimitives = preload("res://core/physical/recording_primitives.gd")
const STILL := {"move_x": 0.0, "move_z": 0.0, "interact": false}
## agent-docs/CONVENTIONS.md's budget for a level's view.
const MOST_PIECES := 580
const MOST_TRIANGLES := 240000
var checks := 0
var failures := 0
var _key := ""

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	Registry.new_runs_bonk = true # A level of now, not a recorded one (tests/recorded_rules.gd).
	for key: String in Levels.wanted():
		_key = key
		await _level(key)
	print("SPACE SCREEN: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _level(key: String) -> void:
	var game: Node = load("res://relay_preview.gd").new()
	game.chapter_key = key
	game.settings = {"sound": false, "haptics": false, "reduced_motion": false, "assistance": true, "photo_prompts": false, "left_handed": false}
	root.add_child(game)
	for _i in range(3000):
		if not game.building() and game.mode == "ready": break
		await process_frame
	_check(game.mode == "ready", "It opens on the play screen")
	if game.mode != "ready": return
	game._begin()
	game.set_physics_process(false)
	game.set_process(false)
	for _i in range(10): await process_frame
	game.world.set_process(false)
	game.mode = "play"
	game.running = true
	game.advance_input(STILL)
	_jump(game)
	var level := Registry.definition(key)
	await _once(game, level)
	var found: Dictionary = Witness.play(key, Space.route(key))
	for index in range(found.pairs.size()):
		var stage_id := str(level.stages[index].id)
		if index > 0: await _show_stage(game, level, stage_id)
		_drawn(game, key, stage_id)
		_floats(game, stage_id, Play.turn(key, stage_id, [], found.checkpoints[index].duplicate(true)).sim)
		var turns: Array = found.pairs[index].turns
		for number in range(turns.size()):
			game.sim = Play.turn(key, stage_id, turns.slice(0, number), found.checkpoints[index].duplicate(true)).sim
			game.role = "a" if number == 0 else "b"
			game.world.present(game.sim.snapshot(), true)
			for frame: Dictionary in RecordingPrimitives.expand_recording_inputs(turns[number]):
				if game.sim.finished: break
				game.world.present(game.sim.step(frame))
				game.world._process(1.0 / 30.0)
			game._update_hud(game.sim.snapshot())
		_check(game.sim.complete, "Its ROUTE ends %s on the screen" % stage_id)
		await _folded(game)
		await _budget(game, stage_id)
	game.queue_free()
	await process_frame

## A ready card, Begin and Retry show the stage on screen again: what floats round it is there once.
func _once(game: Node, level: Dictionary) -> void:
	var drifting: Callable = func() -> Array: return _floating(game)
	var before: Array = drifting.call()
	await _show_stage(game, level, str(level.stages[0].id))
	_check(drifting.call() == before, "Showing the stage again builds nothing twice")

## The scenery folds over real frames, which a test plays through in none: what is counted is what a player's screen draws.
func _folded(game: Node) -> void:
	while game.world.scenery_folding():
		game.world._process(0.0)
		await process_frame

func _show_stage(game: Node, level: Dictionary, stage_id: String) -> void:
	for stage: Dictionary in level.stages:
		if str(stage.id) == stage_id: await game.world.show_stage(stage)
	for _i in range(5): await process_frame

func _jump(game: Node) -> void:
	var button: Button = game.controls.jump_button
	_check(button != null and button.visible, "The Jump button shows")
	button.pressed.emit()
	_check(game.jump_pressed, "A tap asks for a jump")
	var slot: String = game.sim.active_slot
	var pip: Node3D = game.world.actors[slot]
	var from := pip.position.y
	game.advance_input(STILL.merged({"jump": true}))
	var most := 0.0
	for _i in range(40):
		game.advance_input(STILL)
		game.world._process(1.0 / 30.0)
		most = maxf(most, pip.hop_lift)
	_check(most > 0.85 and most < 1.05 and is_equal_approx(pip.position.y, from), "The body rises a metre, its shadow stays on the floor (%.2f, %.2f)" % [most, pip.position.y])
	for _i in range(60):
		game.advance_input(STILL)
		game.world._process(1.0 / 30.0)
	_check(is_zero_approx(pip.hop_lift), "And comes down (%.3f)" % pip.hop_lift)
	var items: Dictionary = game.sim._mechanisms.get("items", {})
	if items.is_empty(): return
	var id: String = items.keys()[0]
	var held: Dictionary = items[id].duplicate()
	game.sim._take(id, slot)
	game.jump_pressed = false
	button.pressed.emit()
	_check(not game.jump_pressed and is_instance_valid(game._toast_line), "Full hands answer with a toast")
	game.sim._mechanisms.items[id] = held

## What the simulation stands on is what is drawn there: no solid prop was moved, shrunk or left out by the placer.
func _drawn(game: Node, key: String, stage_id: String) -> void:
	var drawn: Dictionary = {}
	for prop: Node in game.world.find_children("*", "Node3D", true, false):
		var spec: Dictionary = prop.get_meta("dressing_spec", {})
		if not spec.is_empty(): drawn[_name(spec)] = float(spec.get("size", 1.0))
	var data: Dictionary = Space.file(key).DATA
	for spec: Dictionary in data.props.get("*", []) + data.props.get(stage_id, []):
		if not Kit.solid(spec).is_empty(): _check(is_equal_approx(float(drawn.get(_name(spec), 0.0)), float(spec.get("size", 1.0))), "The %s is drawn where it is stood on (off a floor's edge, or into another prop?)" % _name(spec))

static func _floating(game: Node) -> Array: return game.world.terrain.find_children("Drift*", "Node3D", true, false)

## What floats beside the floors is stood on where it is drawn: each solid top (content/space/adrift.gd) has a drawn one within
## TOP_OFF cm of it over its middle, that never moves, and a rock's is as wide. What drifts is no solid.
const TOP_OFF := 9.0
const RIM_OFF := 7.0
## A pip on one is in view, this much of the screen's height inside its edges, once the camera has come along.
const IN_VIEW := 0.06
const SETTLED := 60

func _floats(game: Node, stage_id: String, sim: RefCounted) -> void:
	var laid: Dictionary = game.world._shown_stage.get("adrift", {})
	_check(_floating(game).size() == laid.rocks.size() + laid.things.size(), "%s: every rock and lost thing is drawn" % stage_id)
	var still: int = (laid.rocks + laid.things).filter(func(place: Array) -> bool: return place[-1] == 1).size()
	_check(game.world._drifters.size() == _floating(game).size() - still, "%s: what is stood on doesn't drift" % stage_id)
	var places: Callable = func() -> Array: return _floating(game).filter(func(node: Node) -> bool: return not game.world._drifters.any(func(drifter: Dictionary) -> bool: return drifter.node == node)).map(func(node: Node3D) -> Transform3D: return node.global_transform)
	var before: Array = places.call()
	for _i in range(60): game.world._process(1.0 / 30.0)
	_check(places.call() == before, "%s: what is stood on keeps still" % stage_id)
	var faces := PackedVector3Array()
	for node: Node in _floating(game):
		for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			if mesh.name == &"ContactShadow": continue
			for corner: Vector3 in mesh.mesh.get_faces(): faces.append(mesh.global_transform * corner)
	var view: Rect2 = game.world.get_viewport().get_visible_rect()
	for drum: Dictionary in sim._low.drums:
		if not Adrift.is_adrift(str(drum.id)): continue
		var there: Dictionary = sim.snapshot().duplicate(true)
		there.players[sim.active_slot].merge({"x": int(drum.x), "z": int(drum.z), "height": int(drum.top), "surface_id": LowGravity.ON + str(drum.id)}, true)
		game.world.present(there, true)
		for _i in range(SETTLED): game.world._process(1.0 / 30.0)
		var seen: Vector2 = game.world.camera.unproject_position(game.world.actors[sim.active_slot].global_position + Vector3(0.0, 0.4, 0.0))
		_check(view.grow(-view.size.y * IN_VIEW).has_point(seen), "%s: a pip on %s is in view: at %s of %s" % [stage_id, drum.id, seen, view.size])
		var top := _top_at(faces, Vector2(drum.x, drum.z) / 100.0, float(drum.top) / 100.0)
		_check(absf(top * 100.0 - float(drum.top)) <= TOP_OFF, "%s: %s is stood on at %d and drawn at %.0f" % [stage_id, drum.id, drum.top, top * 100.0])
		if "_rock-" not in str(drum.id): continue
		for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var rim := Vector2(drum.x, drum.z) + way * (float(drum.radius) - RIM_OFF)
			_check(absf(_top_at(faces, rim / 100.0, float(drum.top) / 100.0) * 100.0 - float(drum.top)) <= TOP_OFF, "%s: %s is drawn as wide as it is stood on, at %s: %.0f for %d" % [stage_id, drum.id, rim, _top_at(faces, rim / 100.0, float(drum.top) / 100.0) * 100.0, drum.top])

## The drawn height at `at` nearest to `height` (m), far below when nothing is drawn there.
static func _top_at(faces: PackedVector3Array, at: Vector2, height: float) -> float:
	var found := -1000.0
	for index in range(0, faces.size(), 3):
		var a := Vector2(faces[index].x, faces[index].z)
		var b := Vector2(faces[index + 1].x, faces[index + 1].z)
		var c := Vector2(faces[index + 2].x, faces[index + 2].z)
		if at.x < minf(a.x, minf(b.x, c.x)) or at.x > maxf(a.x, maxf(b.x, c.x)) or at.y < minf(a.y, minf(b.y, c.y)) or at.y > maxf(a.y, maxf(b.y, c.y)): continue
		var area := (b - a).cross(c - a)
		if absf(area) < 0.0000001: continue
		var u := (b - at).cross(c - at) / area
		var v := (c - at).cross(a - at) / area
		if u < -0.001 or v < -0.001 or u + v > 1.001: continue
		var here := faces[index].y * u + faces[index + 1].y * v + faces[index + 2].y * (1.0 - u - v)
		if absf(here - height) < absf(found - height): found = here
	return found

static func _name(spec: Dictionary) -> String:
	var at: Array = spec.get("at", spec.get("from", [0, 0]))
	return "%s at [%d, %d]" % [spec.get("kind", ""), int(at[0]), int(at[1])]

func _budget(game: Node, stage_id: String) -> void:
	# What is drawn is the folded scenery, which takes a few frames after a stage is built.
	while game.world.scenery_folding():
		game.world._process(0.0)
		await process_frame
	var pieces := 0
	var triangles := 0
	var most: Dictionary = {}
	for node: Node in game.world.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		if mesh == null or not (node as MeshInstance3D).is_visible_in_tree(): continue
		pieces += mesh.get_surface_count()
		var group := "/".join(Array(str(game.world.get_path_to(node)).split("/").slice(1, 4)).map(func(part: String) -> String: return part.rstrip("0123456789")))
		most[group] = int(most.get(group, 0)) + mesh.get_surface_count()
		for surface in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(surface)
			triangles += (arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX] != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	var groups := most.keys()
	groups.sort_custom(func(a: String, b: String) -> bool: return most[a] > most[b])
	print("  %s %s: %d pieces, %d triangles drawn; most in %s" % [_key, stage_id, pieces, triangles, ", ".join(groups.slice(0, 12).map(func(group: String) -> String: return "%s %d" % [group, most[group]]))])
	_check(pieces <= MOST_PIECES and triangles <= MOST_TRIANGLES, "%s stays in the draw budget: %d pieces of %d, %d triangles of %d" % [stage_id, pieces, MOST_PIECES, triangles, MOST_TRIANGLES])

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(_key + ": " + label)
		print("FAIL: %s: %s" % [_key, label])
