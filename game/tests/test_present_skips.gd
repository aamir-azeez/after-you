extends SceneTree
## A world shows only what changed since the last snapshot: crossings, water at rest, stones, sunk decks, letter tiles,
## bells, goals, signs and label bubbles keep still while their own part of the snapshot does (light_world _note_routes, kit/water_bodies.gd
## moves, kit/label_bubble.gd sync and the like). Here every tick of a whole golden turn, of every stage of each big
## level, is shown on two worlds: one as the game shows it, and one made to forget what it showed last before every
## snapshot, so it shows everything. They must look the same whenever anything opened, shut, moved or was carried,
## every while between, and after a jump, a restart, skipped ticks, Reduce motion, a quality change and the next stage.
const Registry = preload("res://services/chapter_registry.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const ChapterChain = preload("res://tests/chapter_chain.gd")
const FoldLook = preload("res://tests/fold_look.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const DELTA := 1.0 / 60.0
## Whole looks compared at least this often (ticks), and at most this often while things change.
const EVERY := 120
const LEAST := 12
## Once nothing was opened, shut, moved or carried for this long (ticks), only every fourth tick is shown, as a fast-forward shows them.
const QUIET := 20
var checks := 0
var failures := 0
## Snapshots shown, and those at which the game's world had no crossing to show again.
var shown := 0
var skipped := 0
var looks := 0
## The one clock whoever works in time with a sound keeps in both worlds (kit/talker.gd "beat"): their own is the phone's, read a
## moment later in the second world.
var _clock := 0.0

## What the snapshot is handed over in: one Dictionary written over in place, as a caller may.
var _live: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(message)
	print("FAIL: " + message)

## The levels this suite plays; Fog Marsh takes as long as the rest together, so test_present_skips_marsh.gd plays it.
func _levels() -> Array:
	return ["first-steps@2", "the-falls@1", "turn-of-the-tide@3"]

func _run() -> void:
	for key: String in _levels():
		var started := Time.get_ticks_msec()
		_level(key)
		print("present_skips %s: %d ms" % [key, Time.get_ticks_msec() - started])
	_check(skipped > shown / 2, "Most snapshots leave every crossing as it stands (%d of %d)" % [skipped, shown])
	await process_frame
	print("PRESENT SKIPS: %d checks, %d looks, %d failures" % [checks, looks, failures])
	quit(1 if failures else 0)

## Every stage's closing turn (it holds the friend's turn too): {stage, checkpoint, states}.
func _stages(key: String) -> Array:
	var level := Registry.definition(key)
	var chain := ChapterChain.read(key)
	var result: Array = []
	for index in range(chain.pairs.size()):
		var turns: Array = chain.pairs[index].turns
		var turn: Dictionary = turns[-1]
		var sim: RefCounted
		if turns.size() > 1: sim = ChapterChain.receiver(key, level, {"stage_index": index, "at": chain.checkpoints[index], "prior": turns[-2], "turn": turn, "earlier": turns.slice(0, turns.size() - 2)})
		else:
			sim = Registry.simulation_script(key).new()
			Registry.reset_simulation(sim, key, level, str(turn.stage_id), chain.checkpoints[index], {}, "a", turn)
		var states: Array = [sim.snapshot().duplicate(true)]
		for frame: Dictionary in sim.expand_recording_inputs(turn): states.append(sim.step(frame).duplicate(true))
		_check(sim.error.is_empty() and states.size() > 30, "%s stage %d: its golden turn plays" % [key, index + 1])
		result.append({"stage": sim.stage_by_id(level, str(turn.stage_id)), "checkpoint": chain.checkpoints[index], "states": states})
	return result

func _level(key: String) -> void:
	var pair: Array[Node3D] = []
	for index in range(2):
		var world: Node3D = Registry.world_script(key).new()
		root.add_child(world)
		world.process_mode = Node.PROCESS_MODE_DISABLED
		GraphicsPolicy.apply(world, {"graphics_quality": "balanced"})
		world.load_level(Registry.definition(key))
		pair.append(world)
	var stages := _stages(key)
	for index in range(stages.size()):
		var entry: Dictionary = stages[index]
		var states: Array = entry.states
		var name := "%s stage %d" % [key, index + 1]
		for world: Node3D in pair:
			world.show_stage(entry.stage)
			world.present_history(entry.checkpoint)
			world.fold_over_frames = false
			world._fold_static_scenery()
		_show(pair, states[0], true)
		_same(pair, name + " opens")
		var last: Array = []
		var looked := 0
		var changed := 0
		var now: Array = []
		for tick in range(1, states.size()):
			var parts := _parts(states[tick])
			if parts != now: changed = tick
			now = parts
			var end := tick == states.size() - 1
			if tick - changed > QUIET and tick % 4 != 0 and not end: continue
			_show(pair, states[tick], false)
			if (now != last and tick - looked >= LEAST) or tick - looked >= EVERY or end:
				_same(pair, "%s tick %d" % [name, tick])
				looked = tick
				last = now
		for world: Node3D in pair: _check_casts(world, name)
		# A jump back, the ticks after it, a restart, and a quick wait that shows only some ticks.
		_show(pair, states[states.size() / 2], true)
		_same(pair, name + " after a jump")
		for tick in range(states.size() / 2 + 1, mini(states.size() / 2 + 20, states.size())): _show(pair, states[tick], false)
		_same(pair, name + " plays on after a jump")
		_show(pair, states[0], true)
		_same(pair, name + " after a restart")
		for tick in range(0, states.size(), 24): _show(pair, states[tick], false)
		_same(pair, name + " after a quick wait")
		# The settings changed while it plays.
		for world: Node3D in pair:
			world.reduced_motion = true
			GraphicsPolicy.apply(world, {"graphics_quality": "low"})
		_show(pair, states[states.size() / 3], false)
		_same(pair, name + " under Reduce motion, on Low")
		for world: Node3D in pair:
			world.reduced_motion = false
			GraphicsPolicy.apply(world, {"graphics_quality": "balanced"})
		_show(pair, states[states.size() / 2], false)
		_same(pair, name + " with the settings back")
	for world: Node3D in pair: world.free()

## What a snapshot opens, shuts, moves or carries.
static func _parts(state: Dictionary) -> Array:
	var carried: Array = []
	for slot: Variant in state.get("players", {}): carried.append(state.players[slot].get("carrying", ""))
	return [carried, state.get("bridges"), state.get("levers"), state.get("controls"), state.get("selectors"), state.get("hold_pads"), state.get("drowned"), state.get("complete"), state.get("route_progress", {}).get("closing", {}).keys()].duplicate(true)

func _show(pair: Array[Node3D], state: Dictionary, immediate: bool) -> void:
	_write_over(_live, state)
	_forget(pair[1])
	for world: Node3D in pair: world.present(_live, immediate)
	shown += 1
	if not pair[0]._routes_moved: skipped += 1
	for frame in range(2):
		_clock += DELTA
		for world: Node3D in pair:
			for talker: Node3D in world.talkers.values(): talker.beat = _clock
			world._process(DELTA)
			for bubble: Node in _bubbles(world): bubble._process(DELTA)
		_forget(pair[1])

static func _write_over(into: Dictionary, from: Dictionary) -> void:
	for key: Variant in into.keys():
		if not from.has(key): into.erase(key)
	for key: Variant in from:
		if from[key] is Dictionary and into.get(key) is Dictionary: _write_over(into[key], from[key])
		else: into[key] = from[key].duplicate(true) if from[key] is Dictionary or from[key] is Array else from[key]

static func _bubbles(world: Node3D) -> Array:
	return world._bubbles.filter(func(bubble: Variant) -> bool: return is_instance_valid(bubble)) if "_bubbles" in world else []

## Everything the world keeps of what it last showed, so its next snapshot and frame show it all.
func _forget(world: Node3D) -> void:
	world._routes_seen = {}
	if "waters" in world and world.waters != null:
		world._stones_rest = -1
		world.waters._flowing = true
		world.waters._paced = true
		for id: String in world._sunk:
			var deck: Dictionary = world._sunk[id]
			deck.poses = -1
			deck.shown = Vector3(NAN, NAN, NAN)
			deck.piece.still = false
			deck.piece._places.clear()
	world.pair_tags._seen_gates = []
	if "hands_signs" in world: world.hands_signs._showing = true
	for piece: RefCounted in world.goal_pieces.values():
		piece._plate = Vector2.INF
		piece._missing = true
		if piece.chime != null: piece.chime._posed = NAN
	for bubble: Node in _bubbles(world):
		bubble._inputs_fitted = []


## Whether both worlds show alike: every named node and drawn piece (tests/fold_look.gd; where a hidden node stands is
## nobody's business), each label's tail, the rings on the water and the foam round the stones.
func _same(pair: Array[Node3D], label: String) -> void:
	looks += 1
	var seen: Array = pair.map(_look)
	_check(seen[0] == seen[1], label + ": shows the same as a world that shows everything")
	if seen[0] == seen[1]: return
	for side in range(2):
		var only: Array = seen[side].filter(func(row: String) -> bool: return row not in seen[1 - side])
		for row: String in only.slice(0, 3): print("  %s: %s" % [["skipping", "whole"][side], row.substr(0, 260)])

func _look(world: Node3D) -> Array:
	var rows: Array = []
	for row: String in FoldLook.look(world):
		if row.begins_with("drawn "): rows.append_array(Array(row.trim_prefix("drawn ").split("; ")))
		elif not row.ends_with(" false"): rows.append(row)
	for bubble: Node in _bubbles(world):
		if not bubble.visible: continue
		rows.append("bubble %s %s %.3f %.3f %.3f" % [bubble.name if not str(bubble.name).begins_with("@") else "", str(bubble.global_position.snappedf(0.001)), bubble._stretch, bubble._sink, bubble.lift])
	if "waters" in world and world.waters != null:
		rows.append("rings %s" % str(world.waters.look.ring_spots()))
		for id: String in world._stones:
			var foam: Variant = world._stones[id].foam
			if foam != null: rows.append("foam %s %s %s" % [id, str(foam.shown), str(foam.at)])
		for id: String in world._sunk:
			var piece: RefCounted = world._sunk[id].piece
			rows.append("deck %s %s %.4f %s %s %s" % [id, piece.is_sunk(), piece.sag(), piece._waterline._clock_seen if piece._waterline != null else NAN, str(piece.waterline_cuts()), str(piece._slides.map(func(slide: Dictionary) -> Vector3: return (slide.node as Node3D).position))])
	rows.append("tags %s" % str(world.pair_tags._states))
	return rows

## The sun's shadows of what stands raised, worked out only for the floors they can reach: every other floor's would
## have shaded nothing on it, and what is kept from one gather to the next is what a new one casts.
func _check_casts(world: Node3D, name: String) -> void:
	var layers: Array = world.find_children("*", "", true, false).filter(func(node: Node) -> bool: return node.get_script() == ContactShadows)
	if layers.is_empty(): return
	var layer: Node3D = layers[0]
	layer.touch()
	layer.refresh(DELTA)
	while not layer._to_cast.is_empty(): layer.refresh(DELTA)
	var near: Array = ContactShadows._stood(layer._grounds)
	var all: Array = near.map(func(floor_now: Array) -> Array: return [floor_now[0], floor_now[1], floor_now[2], Rect2(-1.0e4, -1.0e4, 2.0e4, 2.0e4), floor_now[4]])
	var fair := true
	var lost := 0
	for entry: Array in layer._raised:
		for part: Dictionary in entry[3]:
			var some: Dictionary = {}
			var every: Dictionary = {}
			ContactShadows._raised_casts(part, entry[1], near, layer._sun, some)
			ContactShadows._raised_casts(part, entry[1], all, layer._sun, every)
			for ground: Node3D in every:
				var rect: Rect2 = ground.get_meta(ContactShadows.GROUND_RECT_META)
				var falls: Array = every[ground].filter(func(cast: Array) -> bool:
					return ContactShadows._stamp_box(ContactShadows._texels(rect), rect, ContactShadows._records([], [cast], false)[0]).size.x >= 0)
				var kept: Array = some.get(ground, []).filter(func(cast: Array) -> bool:
					return ContactShadows._stamp_box(ContactShadows._texels(rect), rect, ContactShadows._records([], [cast], false)[0]).size.x >= 0)
				lost += every[ground].size() - some.get(ground, []).size()
				fair = fair and falls == kept
		var again: Array = [entry[0], entry[1], {}, null]
		layer._cast_raised(again, near)
		fair = fair and again[2] == entry[2]
	_check(fair, name + ": every raised shadow that falls on a floor is on it")
	_check(layer._raised.is_empty() or lost > 0, name + ": the shadows that miss a floor are left out")
