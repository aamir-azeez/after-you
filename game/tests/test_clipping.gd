extends SceneTree
## Clipping sweep (the rules are tests/clip_faults.gd). For every registered
## chapter, each stage is built as the game does and its recorded turns are
## played; the world is sampled when the stage starts (every mesh against every
## other: dressing through walls, floors, rails and each other) and every
## SAMPLE_TICKS ticks after (each piece that moved, wherever it is, against
## everything: a bucket, lift, door or stair sweeps its whole travel through the
## samples; and each pip's body against every solid, so a walk through a prop
## shows). A finding fails the suite unless KNOWN names it with why it stays.
##
## Chapters in GATED fail on any finding; the others are swept and only
## summarised (ADVISORY lines: how many clips, and the commonest kinds), until
## they are cleaned and join GATED. Walls drawn into their own deck, a bank under
## a floor's edge and the like are what most of them hold.
##
## AY_CLIP_KEYS=a,b limits the chapters; AY_CLIP_PRINT=1 prints every finding
## (also the known and advisory ones) for reading, AY_CLIP_FULL=1 sweeps the
## advisory chapters' moving parts and pips too.
const Registry = preload("res://services/chapter_registry.gd")
const Chain = preload("res://tests/chapter_chain.gd")
const ClipFaults = preload("res://tests/clip_faults.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const StaticBatch = preload("res://presentation/kit/static_batch.gd")
const SAMPLE_TICKS := 6
const DELTA := 1.0 / 60.0
## Findings that stay, by chapter: a part of the line each finding prints, with
## why. An entry that matches nothing fails, so the list only shrinks.
const KNOWN := {}
## Chapters whose clips fail the suite. Add a chapter once its clips are fixed or in KNOWN.
const GATED := ["the-wishing-well@2", "the-wishing-well@3"]
## How many kinds of an advisory chapter's clips are printed.
const ADVISORY_KINDS := 12
var checks := 0
var failures := 0
var _known_seen: Dictionary = {}
var _print_all := false
var _full := false
## Advisory chapter -> {kind of clip: count}.
var _advisory: Dictionary = {}
var _kind_cleaner := RegEx.create_from_string("( at \\([^)]*\\))|(\\d+\\.\\d+x\\d+\\.\\d+x\\d+)|(tick \\d+)|(\\(depth[^)]*\\))|(\\(\\d+% of its body\\))|(stands at \\([^)]*\\))")

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
		print("FAIL: " + message)
	return value

func _run() -> void:
	_print_all = OS.get_environment("AY_CLIP_PRINT") == "1"
	_full = OS.get_environment("AY_CLIP_FULL") == "1"
	# The scenery folds into big batches; the sweep reads every mesh on its own.
	StaticBatch.enabled = false
	var keys: Array[String] = Registry.keys()
	var only := OS.get_environment("AY_CLIP_KEYS")
	if not only.is_empty(): keys = keys.filter(func(key: String) -> bool: return key in only.split(","))
	for key: String in keys: await _chapter(key)
	for key: String in KNOWN:
		for part: String in KNOWN[key]:
			if not only.is_empty() and key not in only.split(","): continue
			_check(_known_seen.has(key + "|" + part), "A known clip in %s no longer happens, drop it from KNOWN: %s" % [key, part])
	for key: String in _advisory:
		var kinds: Dictionary = _advisory[key]
		var order: Array = kinds.keys()
		order.sort_custom(func(a: String, b: String) -> bool: return kinds[a] > kinds[b])
		var total := 0
		for kind: String in order: total += int(kinds[kind])
		print("ADVISORY %s: %d clips in %d kinds" % [key, total, order.size()])
		for kind: String in order.slice(0, ADVISORY_KINDS): print("  %d x %s" % [kinds[kind], kind])
	print("CLIPPING: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _chapter(key: String) -> void:
	var chain := Chain.read(key)
	var level: Dictionary = chain.definition
	var engine: Script = Registry.simulation_script(key)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var world: Node3D = Registry.world_script(key).new()
	viewport.add_child(world)
	GraphicsPolicy.apply(world, {"graphics_quality": "balanced"})
	world.configure_camera_exploration(func() -> bool: return false, func(_point: Vector2) -> bool: return false)
	world.load_level(level)
	var reported: Dictionary = {}
	for index in range(chain.pairs.size()):
		var recorded: Array = chain.pairs[index].turns
		var checkpoint: Dictionary = chain.checkpoints[index]
		var stage: Dictionary = engine.stage_by_id(level, str(recorded[0].stage_id))
		for turn in range(recorded.size()):
			# The first and the last turn of a stage: the middle ones replay the same places.
			if turn != 0 and turn != recorded.size() - 1: continue
			# A chapter not gated yet is read as each stage starts only (its moving parts and
			# pips take minutes); AY_CLIP_FULL=1 plays its turns too.
			if key not in GATED and not _full and turn != 0: continue
			await _turn(key, world, engine, level, stage, checkpoint, recorded, turn, reported)
	viewport.free()

func _turn(key: String, world: Node3D, engine: Script, level: Dictionary, stage: Dictionary, checkpoint: Dictionary, recorded: Array, turn: int, reported: Dictionary) -> void:
	var record: Dictionary = recorded[turn]
	var sim: RefCounted = engine.new()
	sim.catch_assistance = bool(record.get("catch_assistance", true))
	var prior: Dictionary = recorded[turn - 1] if turn > 0 else {}
	var earlier: Array = recorded.slice(0, turn - 1) if turn > 1 else []
	if not _check(Registry.reset_simulation(sim, key, level, str(record.stage_id), checkpoint, prior, str(record.role), record, earlier), "Registry reset accepts the fixture: %s %s" % [key, record.stage_id]): return
	await world.show_stage(stage)
	world.present_history(checkpoint)
	world.present(sim.snapshot().duplicate(true), true)
	_frames(world, 3)
	var skip: Array = world.actors.values()
	for carried: String in ["seed", "garden_activation"]:
		if carried in world and is_instance_valid(world.get(carried)): skip.append(world.get(carried))
	if "_item_pieces" in world:
		for piece: Variant in world._item_pieces.values(): skip.append(piece.root)
	var to_local: Transform3D = world.terrain.global_transform.affine_inverse()
	var solids := ClipFaults.solids(world, skip)
	var where := "%s %s turn %s" % [key, stage.id, "abcdefgh"[turn]]
	_check(solids.size() > 20, "The clipping sweep sees the built scenery: " + where)
	# Everything against everything, once, as the stage starts.
	for hit: Dictionary in ClipFaults.faults(solids): _report(key, where, "static", hit, reported)
	if key not in GATED and not _full: return
	var inputs: Array = engine.expand_recording_inputs(record)
	var swept := 0
	for tick in range(inputs.size()):
		var snap: Dictionary = sim.step(inputs[tick])
		if tick % SAMPLE_TICKS != SAMPLE_TICKS - 1 and tick != inputs.size() - 1: continue
		world.present(snap.duplicate(true))
		_frames(world, SAMPLE_TICKS)
		var movers: Array = []
		for index in range(solids.size()):
			var solid: Dictionary = solids[index]
			if not is_instance_valid(solid.node): continue
			if ClipFaults.moved(solid, to_local):
				ClipFaults.refresh(solid, to_local)
				movers.append(index)
		swept += movers.size()
		if not movers.is_empty():
			for hit: Dictionary in ClipFaults.faults(solids, movers): _report(key, where, "moving at tick %d" % tick, hit, reported)
		for slot: String in world.actors:
			var actor: Node3D = world.actors[slot]
			var at: Vector3 = to_local * actor.global_position
			for hit: Dictionary in ClipFaults.pip_faults(at, solids):
				_report_pip(key, where, tick, slot, at, hit, reported)
		for cover: Dictionary in ClipFaults.covered_marks(world, solids):
			var line := "A throw mark is covered in %s at tick %d: %s lies under %s" % [where, tick, cover.mark, cover.solid.name]
			if not reported.has(line):
				reported[line] = true
				_finding(key, line)
	_check(true, "swept %s: %d solids, %d moved samples" % [where, solids.size(), swept])

func _report(key: String, where: String, when: String, hit: Dictionary, reported: Dictionary) -> void:
	var signature := "%d|%d" % [mini(int(hit.a.id), int(hit.b.id)), maxi(int(hit.a.id), int(hit.b.id))]
	if reported.has(signature): return
	reported[signature] = true
	_finding(key, "Clipping in %s (%s): %s" % [where, when, ClipFaults.describe(hit)])

func _report_pip(key: String, where: String, tick: int, slot: String, at: Vector3, hit: Dictionary, reported: Dictionary) -> void:
	var signature := "pip|%s|%d" % [where, int(hit.solid.id)]
	if reported.has(signature): return
	reported[signature] = true
	_finding(key, "A pip clips in %s at tick %d: %s stands at (%.2f, %.2f, %.2f) inside %s (%.0f%% of its body)" % [where, tick, slot, at.x, at.y, at.z, hit.solid.name, float(hit.share) * 100.0])

func _finding(key: String, line: String) -> void:
	for part: String in KNOWN.get(key, {}):
		if line.contains(part):
			_known_seen[key + "|" + part] = true
			if _print_all: print("KNOWN " + line)
			return
	if key not in GATED:
		var kind := _kind_cleaner.sub(line.replace("Clipping in %s " % key, ""), "", true)
		var kinds: Dictionary = _advisory.get(key, {})
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		_advisory[key] = kinds
		return
	if _print_all: print("FINDING " + line)
	_check(false, line)

## One emulated engine frame per step: every processing node, in engine order.
func _frames(world: Node, count: int) -> void:
	for _frame in range(count):
		var found: Array = []
		_processing(world, found)
		var order: Array = []
		for index in range(found.size()): order.append([found[index].process_priority, index])
		order.sort()
		for item: Array in order:
			var node: Node = found[item[1]]
			if is_instance_valid(node) and not node.is_queued_for_deletion(): node._process(DELTA)

func _processing(node: Node, found: Array) -> void:
	if node.is_queued_for_deletion(): return
	if node.get_script() != null and node.has_method("_process") and node.is_processing() and node.can_process(): found.append(node)
	for child: Node in node.get_children(): _processing(child, found)
