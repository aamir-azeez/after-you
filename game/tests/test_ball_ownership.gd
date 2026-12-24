extends SceneTree

const World = preload("res://presentation/island_world.gd")
const HomeLayout = preload("res://presentation/home_layout.gd")
const Physical = preload("res://core/cooperative/simulation.gd")
const PhysicalWorld = preload("res://presentation/cooperative_world.gd")
const Registry = preload("res://services/chapter_registry.gd")
const SeedVisual = preload("res://presentation/seed_visual.gd")
const KEY := "rolling-home@2"
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await _ownership_colors()
	await _physical_colors()
	_check(preload("res://presentation/kit/primitives.gd").changed_shared_looks().is_empty(), "Every kit look shared between meshes is as it was made; code that changes a mesh's material takes its own copy (Primitives.own_material): %s" % [preload("res://presentation/kit/primitives.gd").changed_shared_looks()])
	print("BALL OWNERSHIP: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func _fixture(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/"+path))

func _ownership_colors() -> void:
	var world := World.new()
	root.add_child(world)
	world.load_level(HomeLayout.LEVEL)
	var seen: Dictionary = {}
	for status: String in ["held_a", "flying", "held_b"]:
		var state := HomeLayout.opening()
		state.seed.status = status
		seen[status] = true
		var before := JSON.stringify(state)
		world.present(state,true)
		var expected: Color = World.GOLD if status == "held_a" else World.TEAL if status == "held_b" else World.CREAM
		var material := world.seed.material_override as StandardMaterial3D
		# The body stays the icon's white seed, tinted only while held; emission and glow carry the colour.
		var body: Color = SeedVisual.WHITE.lerp(expected, 0.4 if status in ["held_a", "held_b"] else 0.0)
		var glow := world.seed.get_node_or_null("SeedGlow") as MeshInstance3D
		var halo: Color = (glow.material_override as StandardMaterial3D).albedo_color if glow != null else Color.BLACK
		_check(material.albedo_color == body and material.emission == expected and Color(halo, 1.0) == expected,"Seed tint follows its holder: "+status)
		_check(JSON.stringify(state)==before,"Seed presentation leaves the snapshot unchanged")
	_check(seen.has("held_a") and seen.has("flying") and seen.has("held_b"),"Color checks include source, free flight and actual catch")
	world.queue_free()
	await process_frame

## Rolling Home's closing turn of Bring it Home, replayed over the turns before it:
## the first state the ball shows for each controller (a pip, the other pip, nobody)
## and the state it ends fitted in, all from the exact verified route.
func _physical_states() -> Dictionary:
	var level := Registry.definition(KEY)
	var prefix := "cooperative/rolling-home-v2-"
	var first := _fixture(prefix + "bring-it-home-a.json")
	var pass_turn := _fixture(prefix + "bring-it-home-b.json")
	var closing := _fixture(prefix + "bring-it-home-c.json")
	var checkpoint := _fixture(prefix + "weight-of-a-friend-checkpoint.json")
	var states: Dictionary = {}
	var receiver := Physical.new()
	_check(Registry.reset_simulation(receiver, KEY, level, "bring-it-home", checkpoint, pass_turn, "b", closing, [first]), "The closing turn starts over the turns before it")
	var pushed: Dictionary = {"p0": [], "p1": []}
	for input: Dictionary in Physical.expand_recording_inputs(closing):
		var state: Dictionary = receiver.step(input)
		var slot := str(state.props["round-ball"].get("controller_slot", ""))
		if pushed.has(slot) and state.props["round-ball"].status != "fitted": pushed[slot].append(state.duplicate(true))
		if not states.has(slot) and state.props["round-ball"].status != "fitted": states[slot] = state
	_check(receiver.complete and receiver.state_hash() == closing.final_state_hash, "The closing turn is the exact successful native route")
	# The middle of each pip's pushing, where the ball is on the open floor.
	for slot: String in pushed:
		if not pushed[slot].is_empty(): states["mid-" + slot] = pushed[slot][pushed[slot].size() / 2]
	states["fitted"] = receiver.snapshot()
	return states

func _physical_colors() -> void:
	var states := _physical_states()
	_check(states.has("p0") or states.has("p1"), "The route puts the ball under a pip's control")
	var world := PhysicalWorld.new()
	root.add_child(world)
	world.load_level(Registry.definition(KEY))
	var rings_seen := 0
	for name: String in states:
		var state: Dictionary = states[name]
		var before := JSON.stringify(state)
		var slot := str(state.props["round-ball"].get("controller_slot", ""))
		world.present(state, true)
		var color: Color = World.GOLD if slot == "p0" else World.TEAL if slot == "p1" else World.CREAM
		var felt := world._physical_balls["round-ball"] as Node3D
		var model := felt.get_child(0) as MeshInstance3D
		_check(felt.get_child_count() == 1 and model.name == "ball_cloth" and (model.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR] != null, "The felt ball keeps its own vertex colours whoever pushes it: " + name)
		_check(JSON.stringify(state) == before, "Ball presentation changes no native state or proof fields: " + name)
		var ring := world.route_barriers._rings["round-ball"] as MeshInstance3D
		var shown: bool = slot == "p0" or slot == "p1"
		# A ball inside a holder (its dotted outline hidden) shows no ring, even under a pusher.
		for outline: Dictionary in world._ball_outlines.values():
			if outline.prop == "round-ball" and not (outline.node as Node3D).visible: shown = false
		if name == "fitted": shown = false
		rings_seen += int(ring.visible)
		_check(ring.visible == shown, "The ball's ring shows only while a pip pushes it, hidden at rest and in its cradle: " + name)
		if shown:
			_check((ring.material_override as StandardMaterial3D).albedo_color == color and not ring.material_override.albedo_color.is_equal_approx(Color("6d6a64")), "The ring is the pusher's colour, never dark grey: " + name)
			_check(ring.position.is_equal_approx(world._physical_balls["round-ball"].position), "The ring sits round the ball: " + name)
	_check(rings_seen >= 1, "The route has a pip pushing the ball in the open, with its ring shown")
	# The felt ball keeps its real size, and the roll turns its patches.
	var ball := world._physical_balls["round-ball"] as Node3D
	var drawn: AABB = world._drawn_box(ball)
	_check(drawn.size.x > 0.40 and drawn.size.x < 0.43 and drawn.size.y < 0.43 and drawn.size.z < 0.43, "The felt ball is the 20 cm ball: %s" % [drawn.size])
	var keys: Array = states.keys().filter(func(key: String) -> bool: return key.begins_with("mid-"))
	if not keys.is_empty():
		world.present(states[keys[0]], true)
		var turned := ball.basis
		var shifted: Dictionary = (states[keys[0]] as Dictionary).duplicate(true)
		shifted.props["round-ball"]["x"] = float(shifted.props["round-ball"].x) + 10.0
		world.present(shifted, false)
		_check(not ball.basis.is_equal_approx(turned), "Rolling turns the felt ball with it")
	# A pip touching the ball while it sits in its cradle (the cue says p0): still no ring.
	var held: Dictionary = (states["fitted"] as Dictionary).duplicate(true)
	held.props["round-ball"]["controller_slot"] = "p0"
	world.present(held, true)
	_check(not (world.route_barriers._rings["round-ball"] as MeshInstance3D).visible, "The ring stays hidden while the ball is in a holder")
	world.queue_free()
	await process_frame

func _check(okay: bool, label: String) -> void:
	checks+=1
	if not okay:
		failures+=1
		push_error(label)
