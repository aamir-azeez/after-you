extends SceneTree
## The low gravity test level on the real play screen: its Jump button shows there and on no other level's, a tap jumps,
## full hands say why they can't, and the drawn pip rises off the shadow that marks where it will land.
const Level = preload("res://tests/low_gravity/level.gd")
const Dressing = preload("res://tests/low_gravity/dressing.gd")
const Play = preload("res://tests/low_gravity/play.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const STILL := {"move_x": 0.0, "move_z": 0.0, "interact": false}
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	Level.register()
	var game := await _open(Level.KEY)
	game._begin()
	game.set_physics_process(false)
	game.set_process(false)
	for _i in range(10): await process_frame
	game.world.set_process(false)
	game.mode = "play"
	game.running = true
	game.advance_input(STILL)
	# What the simulation stands on is what is drawn there: no solid prop was moved or left out by the placer.
	var drawn: Dictionary = {}
	for prop: Node in game.world.find_children("*", "Node3D", true, false):
		var spec: Dictionary = prop.get_meta("dressing_spec", {})
		if spec.get("solid") is Array: drawn["%s %d %d" % [spec.kind, int(spec.at[0]), int(spec.at[1])]] = float(spec.get("size", 1.0))
	for spec: Dictionary in Dressing.PROPS:
		if spec.has("solid"): _check(is_equal_approx(float(drawn.get("%s %d %d" % [spec.kind, int(spec.at[0]), int(spec.at[1])], 0.0)), float(spec.get("size", 1.0))), "The %s at %s is drawn where it is stood on" % [spec.kind, spec.at])
	var button: Button = game.controls.jump_button
	_check(button != null and button.visible, "The Jump button shows")
	button.pressed.emit()
	_check(game.jump_pressed, "A tap asks for a jump")
	var pip: Node3D = game.world.actors["p0"]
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
	_check(is_zero_approx(pip.hop_lift) and not game.world.low_hops._pips.p0.real is float, "And comes down (%.3f)" % pip.hop_lift)
	var held: Dictionary = game.sim._mechanisms.items.parcel
	game.sim._take("parcel", "p0")
	game.jump_pressed = false
	button.pressed.emit()
	_check(not game.jump_pressed and is_instance_valid(game._toast_line), "Full hands answer with a toast")
	game.sim._mechanisms.items.parcel = held
	# The whole witness drawn on it, turn by turn, with no script error.
	var level := Level.definition()
	var found := Play.witness(level)
	for number in range(1, 4):
		game.sim = Play.turn(level, found.turns.slice(0, number - 1)).sim
		game.role = "a" if number == 1 else "b"
		game.world.present(game.sim.snapshot(), true)
		for input: Dictionary in found.plays[number - 1].inputs:
			if game.sim.finished: break
			game.world.present(game.sim.step(STILL.merged(input, true)))
			game.world._process(1.0 / 30.0)
		game._update_hud(game.sim.snapshot())
	_check(game.sim.complete, "The witness ends the stage on the screen")
	var pieces := 0
	var triangles := 0
	for node: Node in game.world.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		if mesh == null or not (node as MeshInstance3D).is_visible_in_tree(): continue
		pieces += mesh.get_surface_count()
		for surface in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(surface)
			triangles += (arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX] != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	print("  drawn: %d pieces, %d triangles" % [pieces, triangles])
	game.queue_free()
	await process_frame
	print("LOW GRAVITY SCREEN: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _open(key: String) -> Node:
	var game: Node = load("res://relay_preview.gd").new()
	game.chapter_key = key
	game.settings = {"sound": false, "haptics": false, "reduced_motion": false, "assistance": true, "photo_prompts": false, "left_handed": false}
	root.add_child(game)
	for _i in range(3000):
		if not game.building() and game.mode == "ready": break
		await process_frame
	return game

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
		print("FAIL: " + label)
