extends SceneTree
## Every space level (content/space/levels.gd), each on its own: it is sound, its ROUTE finishes every stage, every turn
## replays exactly, everything solid is stood on where it is drawn, and in every state two pips can get a stage into the goal
## is still in reach, no jump skips anything BOOSTS doesn't allow and no pip does it all alone (tests/space/states.gd).
## SPACE_LEVEL=3 in the environment checks slot 3 only.
const Space = preload("res://content/space/levels.gd")
const Kit = preload("res://content/space/kit.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Witness = preload("res://tests/chapter_witness.gd")
const Play = preload("res://tests/space/play.gd")
const States = preload("res://tests/space/states.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const Proof = preload("res://core/physical/two_pair_proof.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const Props = preload("res://presentation/kit/props.gd")
var checks := 0
var failures := 0
var _key := ""

func _initialize() -> void: _run.call_deferred()

static func wanted() -> Array[String]:
	var only := OS.get_environment("SPACE_LEVEL")
	return Space.keys().filter(func(key: String) -> bool: return only.is_empty() or key == "space-%02d@1" % int(only))

func _run() -> void:
	Registry.new_runs_bonk = true # A level of now, not a recorded one (tests/recorded_rules.gd).
	for key: String in wanted():
		_key = key
		print("  %s %s" % [key, Space._own(key, "TITLE", "")])
		if _sound(key):
			_tops(key)
			_stages(key)
	print("SPACE LEVELS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _sound(key: String) -> bool:
	var source := Space.source(key)
	source.erase("gravity")
	var level := Registry.definition(key)
	var problems: Array = StageBlocks.problems(source) + PiecesRules.problems(level)
	_check(problems.is_empty(), "The level is sound: %s" % [problems])
	_check(LowGravity.jumps(level), "Pips can jump on it")
	_check(level.stairs.is_empty(), "No stairs: a ledge to jump up does their job")
	for name: String in ["TITLE", "SUMMARY", "COMPLETION"]: _check(not str(Space._own(key, name, "")).is_empty(), "It has its " + name)
	var goal := str(Space.file(key).DATA.get("goal", ""))
	for stage: Dictionary in level.stages:
		_check(str(Space._own(key, "PIECES", {}).get(str(stage.goal.id), goal)) != "bell", "No bells in space")
		var words: Dictionary = Space._own(key, "STAGES", {}).get(str(stage.id), {})
		_check(["title", "hint_a", "hint_b"].all(func(field: String) -> bool: return not str(words.get(field, "")).is_empty()), "Stage %s has its title and hints" % stage.id)
	return problems.is_empty()

func _tops(key: String) -> void:
	var data: Dictionary = Space.file(key).DATA
	for stage: String in data.props:
		for spec: Dictionary in data.props[stage]:
			var circles := Kit.solid(spec)
			if circles.is_empty():
				_check(spec.has("solid") or str(spec.kind) in Kit.SOFT, "The %s at %s says how it is stood on (\"solid\", [] to walk through)" % [spec.kind, spec.get("at")])
				continue
			var holder := Node3D.new()
			root.add_child(holder)
			var drawn := Props.build(spec, holder, 0.0, true)
			var top := 0.0
			for node: Node in drawn.find_children("*", "MeshInstance3D", true, false):
				var mesh := node as MeshInstance3D
				if mesh.name != &"ContactShadow": top = maxf(top, (mesh.global_transform * mesh.get_aabb()).end.y)
			var given := 0
			for circle: Array in circles: given = maxi(given, int(circle[3]))
			_check(given <= top * 100.0 + 3.0 and given >= top * 100.0 * 0.5, "The %s at %s stands %d cm and is drawn %.0f cm tall" % [spec.kind, spec.get("at"), given, top * 100.0])
			holder.free()

func _stages(key: String) -> void:
	var played: Dictionary = Witness.play(key, Space.route(key))
	_check(played.error.is_empty(), "Its ROUTE finishes it: %s" % played.error)
	var level: Dictionary = played.definition
	for index in range(played.checkpoints.size()):
		if index >= level.stages.size(): break
		var stage_id := str(level.stages[index].id)
		if index < played.pairs.size(): _replays(level, stage_id, played.checkpoints[index], played.pairs[index].turns)
		_states(key, stage_id, Play.turn(key, stage_id, [], played.checkpoints[index].duplicate(true)).sim)

func _states(key: String, stage_id: String, sim: RefCounted) -> void:
	var began := Time.get_ticks_msec()
	var boosts := Space.boosts(key)
	for floor_id: String in boosts: _check(not str(boosts[floor_id]).is_empty(), "BOOSTS says why %s may be skipped to" % floor_id)
	var states := States.new(sim, boosts)
	for lock: String in states.locks(): _check(false, "%s: %s" % [stage_id, lock])
	for skip: String in states.skipped(): _check(false, "%s: %s" % [stage_id, skip])
	for trick: String in states.skipped(true): print("    NOTE: %s: %s" % [stage_id, trick])
	var alone := states.alone()
	_check(alone.is_empty(), "%s: %s" % [stage_id, alone])
	_check(states.fault.is_empty(), "%s: %s" % [stage_id, states.fault])
	print("    %s: %d states, %d locked, %d ms" % [stage_id, states.states, states.locked, Time.get_ticks_msec() - began])

func _replays(level: Dictionary, stage_id: String, begin: Dictionary, made: Array) -> void:
	var turns: Array = made.map(func(turn: Dictionary) -> Dictionary: return JSON.parse_string(JSON.stringify(turn)))
	var proof := Proof.new(Catalog, Simulation, Registry.preferred_rules(_key), Simulation.CURRENT_SIMULATION_VERSION)
	for index in range(turns.size()):
		var prior: Dictionary = turns[index - 1] if index > 0 else {}
		for kept: bool in [true, false]:
			MemoryTrace.enabled = kept
			MemoryTrace.clear()
			var checked: Dictionary = proof._verify_raw(level, turns[index], begin, prior, turns.slice(0, maxi(0, index - 1)))
			_check(checked.valid, "%s turn %d replays exactly, kept world %s (%s)" % [stage_id, index + 1, kept, checked.get("error", "")])
		print("    %s turn %d: %d ticks, %d jumps, %d bytes" % [stage_id, index + 1, turns[index].duration_ticks, LowGravity.parse(turns[index].get("jumps", "")).size(), JSON.stringify(turns[index]).length()])
	MemoryTrace.enabled = true

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(_key + ": " + label)
		print("FAIL: %s: %s" % [_key, label])
