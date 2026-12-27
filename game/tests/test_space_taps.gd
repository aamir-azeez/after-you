extends SceneTree
## Every space level played by hand from its first card to its end card (tests/space/fingers.gd): touches on the real play
## screen's stick, Jump, action, Finish and Save buttons, two at a time as on a phone. SPACE_LEVEL=3 plays slot 3 only.
const Levels = preload("res://tests/test_space_levels.gd")
const Space = preload("res://content/space/levels.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Fingers = preload("res://tests/space/fingers.gd")
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	Registry.new_runs_bonk = true # A level of now, not a recorded one (tests/recorded_rules.gd).
	for key: String in Levels.wanted(): await _level(key)
	print("SPACE TAPS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _level(key: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Registry.local_path(key)))
	var game: Node = load(Registry.solo_scene(key)).instantiate()
	game.settings = {"sound": false, "haptics": false, "reduced_motion": false, "assistance": true, "photo_prompts": false, "left_handed": false}
	root.add_child(game)
	game.set_physics_process(false)
	for _frame in range(3600):
		if not game.building() and game.mode == "ready": break
		await process_frame
	_check(game.chapter_key == key and game.mode == "ready", "%s opens on its first card (%s)" % [key, game.mode])
	var hands := Fingers.new()
	hands.game = game
	for stage: Dictionary in Registry.definition(key).stages:
		var turns: Array = Space.route(key).get(str(stage.id), {}).get("turns", [])
		for number in range(turns.size()):
			var problem: String = await hands.take_turn(turns[number], number == turns.size() - 1)
			_check(problem.is_empty(), "%s %s turn %d played by hand: %s" % [key, stage.id, number + 1, problem])
			if not problem.is_empty(): break
			print("  %s %s turn %d: %d ticks by hand" % [key, stage.id, number + 1, int(hands.sim.tick)])
	_check(game.mode == "complete" and game.journey.chapter_complete(), "%s ends on its end card (%s)" % [key, game.mode])
	game.queue_free()
	await process_frame

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
		print("FAIL: " + label)
