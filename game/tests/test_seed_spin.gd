extends SceneTree
## The thrown seed tumbles while it flies and stands upright otherwise. The spin
## is presentation only: it follows the flown distance, so two presentations of
## the same recording pose the seed identically, and reduced motion keeps it still.
## Each case plays a stage's recorded turns (tests/chapter_chain.gd) through the
## chapter's real world and watches the seed piece (presentation/kit/pieces/carried_item.gd).
const Registry = preload("res://services/chapter_registry.gd")
const Chain = preload("res://tests/chapter_chain.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")
const DELTA := 1.0 / 60.0
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var cases := [
		{"label": "First Steps", "key": Registry.FIRST_STEPS, "stages": ["a-place-to-grow"]},
		{"label": "Relay", "key": Registry.RELAY, "stages": ["relay", "garden"]},
	]
	for case: Dictionary in cases:
		var turns := _turns(case)
		_check(not turns.is_empty(), case.label + " fixture recordings are present")
		if turns.is_empty(): continue
		var first: Dictionary = await _present(case, turns, false)
		var second: Dictionary = await _present(case, turns, false)
		var still: Dictionary = await _present(case, turns, true)
		_check(first.flying > 4 and first.max_angle > 0.6, case.label + ": the thrown seed turns while it flies (%d flying frames, %.2f rad)" % [first.flying, first.max_angle])
		_check(first.upright_ok and first.settled > 0, case.label + ": held and resting seeds stand upright (%d frames)" % first.settled)
		_check(first.glow_ok, case.label + ": the billboard glow keeps an unrotated transform while the seed spins")
		_check(first.leaves_follow, case.label + ": stem and leaf turn with the body")
		_check(first.poses == second.poses and not first.poses.is_empty(), case.label + ": two presentations of the same throw pose the seed identically")
		_check(still.flying == first.flying and is_zero_approx(still.max_angle), case.label + ": reduced motion keeps the flying seed upright")
	print("AFTER YOU SEED SPIN: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## The case's stages' recorded turns: {stage_id, checkpoint, record, prior, earlier, role}, in play order.
func _turns(case: Dictionary) -> Array:
	var chain := Chain.read(case.key)
	var result: Array = []
	for index in range(chain.pairs.size()):
		var stage_id := str(chain.definition.stages[index].id)
		if stage_id not in case.stages: continue
		var turns: Array = chain.pairs[index].turns
		for turn in range(turns.size()):
			if turn == 0: result.append({"stage_id": stage_id, "checkpoint": chain.checkpoints[index], "record": turns[0], "prior": {}, "earlier": [], "role": "a"})
			else: result.append({"stage_id": stage_id, "checkpoint": chain.checkpoints[index], "record": turns[turn], "prior": turns[turn - 1], "earlier": turns.slice(0, turn - 1), "role": "b"})
	return result

func _present(case: Dictionary, turns: Array, reduced: bool) -> Dictionary:
	var level := Registry.definition(case.key)
	var engine: Script = Registry.simulation_script(case.key)
	var result := {"flying": 0, "settled": 0, "max_angle": 0.0, "upright_ok": true, "glow_ok": true, "leaves_follow": true, "poses": []}
	for turn: Dictionary in turns:
		var world: Node3D = Registry.world_script(case.key).new()
		root.add_child(world)
		world.set_process(false)
		world.reduced_motion = reduced
		await world.load_level(level)
		await world.show_stage(engine.stage_by_id(level, turn.stage_id))
		var sim: RefCounted = engine.new()
		sim.catch_assistance = bool(turn.record.get("catch_assistance", true))
		Registry.reset_simulation(sim, case.key, level, turn.stage_id, turn.checkpoint, turn.prior, turn.role, turn.record, turn.earlier)
		world.present(sim.snapshot(), true)
		var piece: RefCounted = world._item_pieces.get("seed")
		_check(piece != null, "The seed has its piece in " + turn.stage_id)
		if piece == null:
			world.free()
			continue
		var body: Node3D = piece.root.get_node("Seed")
		var glow := body.get_node("SeedGlow") as Node3D
		var leaf := body.get_node("SeedLeaf0") as Node3D
		for input: Dictionary in engine.expand_recording_inputs(turn.record):
			var state: Dictionary = sim.step(input)
			world.present(state)
			for frame in range(2):
				world._process(DELTA)
				var flying := CarriedItems.in_flight(state.mechanisms.items.seed)
				var turned: Quaternion = piece.root.quaternion
				result.poses.append([flying, snappedf(turned.x, 0.0001), snappedf(turned.y, 0.0001), snappedf(turned.z, 0.0001), snappedf(turned.w, 0.0001)])
				if flying:
					result.flying += 1
					result.max_angle = maxf(result.max_angle, turned.get_angle())
					var parent_turn: Quaternion = piece.root.get_parent().global_basis.get_rotation_quaternion()
					result.glow_ok = result.glow_ok and glow.global_basis.get_rotation_quaternion().is_equal_approx(parent_turn)
					result.leaves_follow = result.leaves_follow and leaf.get_parent() == body and (leaf.global_position - body.global_position).is_equal_approx(body.global_basis * leaf.position)
				else:
					result.settled += 1
					# A carried seed is turned with its pip, a resting one stands as it was set.
					result.upright_ok = result.upright_ok and body.quaternion.is_equal_approx(Quaternion.IDENTITY) and glow.quaternion.is_equal_approx(Quaternion.IDENTITY) and (piece.holder != null or turned.is_equal_approx(Quaternion.IDENTITY))
		world.free()
	return result

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
