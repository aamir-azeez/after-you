extends SceneTree
## Every space level (content/space/levels.gd), each on its own: it is sound, its ROUTE finishes every stage, every turn
## replays exactly, everything solid is stood on where it is drawn, what floats beside a floor is surely jumped to and back or
## never got to, and in every state two pips can get a stage into the goal
## is still in reach, no jump skips anything BOOSTS doesn't allow and no pip does it all alone (tests/space/states.gd).
## SPACE_LEVEL=3 in the environment checks slot 3 only.
const Space = preload("res://content/space/levels.gd")
const EndingScene = preload("res://services/ending_scene.gd")
const Kit = preload("res://content/space/kit.gd")
const Sets = preload("res://content/space/sets.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Witness = preload("res://tests/chapter_witness.gd")
const Play = preload("res://tests/space/play.gd")
const Reach = preload("res://tests/space/reach.gd")
const States = preload("res://tests/space/states.gd")
const Adrift = preload("res://content/space/adrift.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const Proof = preload("res://core/physical/two_pair_proof.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")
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
		var scene: Variant = Space.file(key).get_script_constant_map().get("ENDING", {})
		if scene is Dictionary and not scene.is_empty(): _check(EndingScene.check(scene).is_empty(), "%s has a last scene that plays: %s" % [key, EndingScene.check(scene)])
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
				_check(spec.has("solid") or str(spec.kind) in Kit.SOFT or Sets.row(str(spec.kind)).has("solid"), "The %s at %s says how it is stood on (\"solid\", [] to walk through)" % [spec.kind, spec.get("at")])
				continue
			var holder := Node3D.new()
			root.add_child(holder)
			var drawn := Props.build(spec, holder, 0.0, true)
			var top := 0.0
			for node: Node in drawn.find_children("*", "MeshInstance3D", true, false):
				var mesh := node as MeshInstance3D
				if mesh.name != &"ContactShadow": top = maxf(top, (mesh.global_transform * mesh.get_aabb()).end.y)
			var given := 0
			for circle: Array in circles: given = maxi(given, int(circle[3]) if circle.size() > 3 else 0)
			_check(given == 0 or given <= top * 100.0 + 3.0 and given >= top * 100.0 * 0.5, "The %s at %s stands %d cm and is drawn %.0f cm tall" % [spec.kind, spec.get("at"), given, top * 100.0])
			holder.free()

func _stages(key: String) -> void:
	var played: Dictionary = Witness.play(key, Space.route(key))
	_eased_at.clear()
	_check(played.error.is_empty(), "Its ROUTE finishes it: %s" % played.error)
	var level: Dictionary = played.definition
	for index in range(played.checkpoints.size()):
		if index >= level.stages.size(): break
		var stage_id := str(level.stages[index].id)
		if Space._own(key, "STUCK", {}).has(stage_id): _stuck(key, stage_id, played.checkpoints[index])
		if index < played.pairs.size(): _replays(level, stage_id, played.checkpoints[index], played.pairs[index].turns)
		for other: Dictionary in Space.also(key).get(stage_id, []):
			var way: Dictionary = Witness._stage(key, level, stage_id, played.checkpoints[index].duplicate(true), other)
			_check(way.error.is_empty(), "%s is also finished by %s: %s" % [stage_id, other.name, way.error])
			if way.error.is_empty(): _replays(level, stage_id, played.checkpoints[index], way.turns)
		_throws(level, level.stages[index], stage_id, played.checkpoints[index])
		_eased(stage_id, Play.turn(key, stage_id, [], played.checkpoints[index].duplicate(true)).sim)
		_adrift(key, stage_id, Play.turn(key, stage_id, [], played.checkpoints[index].duplicate(true)).sim)
		_states(key, stage_id, Play.turn(key, stage_id, [], played.checkpoints[index].duplicate(true)).sim)

## Whatever floats beside the floors (content/space/adrift.gd): one jump gets there from a floor and one gets back, onto the
## floor or what stands on it. All else is further than any jump goes, off a friend in the air too.
func _adrift(key: String, stage_id: String, sim: RefCounted) -> void:
	var low: Dictionary = sim._low
	var floating: Array = low.drums.filter(func(drum: Dictionary) -> bool: return Adrift.is_adrift(str(drum.id)))
	var floors: Array = low.floors.map(func(floor: Dictionary) -> Array: return [_real(floor.rect), 0.0, int(floor.top), [str(floor.id)]])
	var names: Array = floating.map(func(drum: Dictionary) -> String: return str(drum.id).get_slice("_", 1))
	var left := floating.filter(func(drum: Dictionary) -> bool:
		var top := _top(floating, drum)
		return not floors.any(func(floor: Array) -> bool: return _lands(sim, floor, top) in top[3] and _lands(sim, top, floor) != ""))
	_check(left.is_empty(), "%s: what holds still is surely jumped to and back: %s" % [stage_id, left.map(func(drum: Dictionary) -> String: return "%s at %d" % [drum.id, drum.top])])
	print("    %s: %d of what floats is stood on (%s)" % [stage_id, floating.size(), ", ".join(names)])
	# What drifts, by its drawn place: the most it bobs and slides is in the room _out keeps.
	var laid: Dictionary = sim.stage.adrift
	for rock: Array in laid.get("rocks", []):
		if rock[4] == 0: _check(_out(low, Vector2(rock[0], rock[2]), float(rock[3]) * 0.2, int(rock[1])), "%s: the rock adrift at %s is out of reach" % [stage_id, rock])
	var things: Array = Adrift.lost(Space.file(key).DATA, sim.level.islands)
	for index in range(laid.things.size()):
		var at: Array = laid.things[index]
		if at[3] == 1: continue
		for circle: Dictionary in Adrift._circles(things[index], Vector3i(at[0], at[1], at[2])): _check(_out(low, Vector2(circle.at), float(circle.round), int(circle.low)), "%s: the %s adrift at %s is out of reach" % [stage_id, things[index].props[0].kind, at])

## One top of a floating thing, and any of that thing's to come down on.
static func _top(floating: Array, drum: Dictionary) -> Array:
	var same := floating.filter(func(other: Dictionary) -> bool: return str(other.id).rsplit("-", true, 1)[0] == str(drum.id).rsplit("-", true, 1)[0])
	return [Rect2(drum.x, drum.z, 0.0, 0.0), float(drum.radius), int(drum.top), ([drum] + same).map(func(one: Dictionary) -> String: return LowGravity.ON + str(one.id))]

static func _real(rect: Array) -> Rect2: return Rect2(float(rect[0]), float(rect[1]), float(rect[2]) - float(rect[0]), float(rect[3]) - float(rect[1]))

## What the jump that tries for `to` comes down on, "" for a fall or one too long to be sure of.
static func _lands(sim: RefCounted, from: Array, to: Array) -> String:
	var far := Reach.across(sim._low, int(to[2]) - int(from[2]), true)
	if far < 0 or States._gap(from[0], from[1], to[0], to[1]) > far: return ""
	return Reach.steered(sim, from, to, from[3][0])

## Whether nothing jumps to a thing there, off any top this stage has or a friend in the air over it. The engine keeps other
## stages' things too, with no floor under them.
static func _out(low: Dictionary, at: Vector2, wide: float, top: int) -> bool:
	return low.landings.all(func(from: Dictionary) -> bool:
		if from.has("mid") and not Adrift.is_adrift(str(from.id)) and not (low.floors + low.bridges).any(func(floor: Dictionary) -> bool: return int(floor.top) <= int(from.top) and _real(floor.rect).grow(1.0).has_point(from.mid)): return true
		var far := Reach.across(low, top - int(from.get("high", from.top)) - LowGravity.HEAD_CM - int(low.rise), false)
		return far < 0 or States._gap(_real(from.rect), 0.0, Rect2(at, Vector2.ZERO), wide) > far)

## Down in its friend a pip is eased out (LowGravity._ease), wherever that is along a floor's edges and round what stands on it:
## it stays on that floor and never goes through a side, so no jump at a friend is a way past anything. The same for one still in the
## air as its friend gets there: it comes down on nothing lower.
const EVERY_CM := 90
const EASED_TICKS := 16
const EASE_ROOM_CM := 90
## How far past the top of its flight that one is: its body just level with its friend's.
const FALLING := 14
## The spots of this level tried by now, with the sides round them: a later stage tries only what is new in it.
var _eased_at: Dictionary = {}

func _eased(stage_id: String, sim: RefCounted) -> void:
	var me: String = sim.active_slot
	var friend: String = sim._other(me)
	var tried := 0
	var wrong: Array = []
	for floor: Dictionary in sim._low.floors:
		var room := _rect_of(floor.rect).grow(-LowGravity.BODY)
		var spots: Array[Vector2i] = []
		for x in range(room.position.x, room.end.x + 1, EVERY_CM): spots.append_array([Vector2i(x, room.position.y), Vector2i(x, room.end.y)])
		for z in range(room.position.y, room.end.y + 1, EVERY_CM): spots.append_array([Vector2i(room.position.x, z), Vector2i(room.end.x, z)])
		for box: Dictionary in sim._low.boxes:
			var side := _rect_of(box.rect).grow(LowGravity.BODY)
			spots.append_array([side.position, side.end, Vector2i(side.position.x, side.get_center().y), Vector2i(side.get_center().x, side.end.y)])
		for drum: Dictionary in sim._low.drums:
			for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]: spots.append(Vector2i(drum.x, drum.z) + way * (int(drum.radius) + LowGravity.BODY))
		for spot: Vector2i in spots:
			var place := [floor.id, floor.top, spot, LowGravity._walls(sim, spot, int(floor.top), EASE_ROOM_CM)].hash()
			if _eased_at.has(place): continue
			_eased_at[place] = true
			for off: Vector2i in [Vector2i.ZERO, Vector2i(14, 0), Vector2i(-14, 0), Vector2i(0, 14), Vector2i(0, -14)]:
				var pips: Dictionary = {}
				for slot: String in [me, friend]:
					var at := spot + (off if slot == me else Vector2i.ZERO)
					if not room.grow(1).has_point(at) or LowGravity._walled(LowGravity._walls(sim, at, int(floor.top), 0), at, at): break
					pips[slot] = {"x": at.x, "z": at.y, "height": int(floor.top), "surface_id": str(floor.id)}
				if pips.size() < 2: continue
				pips[me]["through"] = 1
				var fell := int(floor.top) + LowGravity.rise(sim._low, int(sim._low.up) + FALLING)
				var in_side := LowGravity._walled(LowGravity._walls(sim, spot + off, fell, 0), spot + off, spot + off)
				for falls: bool in [false] if in_side else [false, true]:
					sim._players = pips.duplicate(true)
					sim.tick = 0
					if falls: sim._players[me].merge({"height": fell, "surface_id": "", "air": [int(sim._low.up) + FALLING, int(floor.top), 0, 0, 0, 0, 0, 0, 0]}, true)
					tried += 1
					for _tick in range(EASED_TICKS):
						var was := Vector2i(int(sim._players[me].x), int(sim._players[me].z))
						var feet := int(sim._players[me].height) - (LowGravity.STEP if falls else 0)
						sim.step({})
						var now: Dictionary = sim._players[me]
						var here := Vector2i(int(now.x), int(now.z))
						var stays: bool = int(now.height) >= int(floor.top) - LowGravity.STEP if falls else not now.has("air") and absi(int(now.height) - int(floor.top)) <= LowGravity.STEP
						# Coming down it steps in from an edge or a side.
						if stays and (falls and not now.has("air") or not LowGravity._walled(LowGravity._walls(sim, was, feet, 8), was, here)):
							# Down and clear of its friend, nothing moves it any more.
							if not now.has("air") and not now.has("through"): break
							continue
						wrong.append("%s%s from %s to %s %s" % [floor.id, " in the air" if falls else "", was, here, now.surface_id])
						break
	_check(not _eased_at.is_empty() and wrong.is_empty(), "%s: eased off its friend a pip stays on its floor and its side of everything (%d tries): %s" % [stage_id, tried, wrong.slice(0, 5)])

static func _rect_of(rect: Array) -> Rect2i: return Rect2i(int(rect[0]), int(rect[1]), int(rect[2]) - int(rect[0]), int(rect[3]) - int(rect[1]))

func _states(key: String, stage_id: String, sim: RefCounted) -> void:
	var began := Time.get_ticks_msec()
	var boosts := Space.allowed(key, "BOOSTS")
	var climbs := Space.allowed(key, "CLIMBS")
	for floor_id: String in boosts: _check(not str(boosts[floor_id]).is_empty(), "BOOSTS says why %s may be got to off a head" % floor_id)
	for floor_id: String in climbs: _check(not str(climbs[floor_id]).is_empty(), "CLIMBS says why one pip may get to %s" % floor_id)
	var states := States.new(sim, boosts, climbs)
	for lock: String in states.locks(): _check(false, "%s: %s" % [stage_id, lock])
	var alone := states.alone()
	_check(alone.is_empty(), "%s: %s" % [stage_id, alone])
	for skip: String in states.skipped(): _check(false, "%s: %s" % [stage_id, skip])
	_check(states.fault.is_empty(), "%s: %s" % [stage_id, states.fault])
	print("    %s: %d states, %d locked, %d ms" % [stage_id, states.states, states.locked, Time.get_ticks_msec() - began])

## A throw a level's FRIEND names needs someone standing where it lands: the quickest run there takes CLEAR ticks longer than
## the flight, with every crossing open. Any other can be outrun, with SLACK to spare.
const CLEAR := 40
const SLACK := 20

func _throws(level: Dictionary, stage: Dictionary, stage_id: String, checkpoint: Dictionary) -> void:
	for thrown: Dictionary in stage.get("throws", []):
		# One a level's RESTS names waits where it lands, in a net: nobody has to catch it.
		if str(thrown.id) in Space._own(_key, "RESTS", []): continue
		var sim: RefCounted = Play.turn(_key, stage_id, [], checkpoint.duplicate(true)).sim
		for id: Variant in sim._routes: sim._routes[id] = true
		var mark: Dictionary = thrown.mark
		sim._players[sim.active_slot] = {"x": int(mark.position_cm[0]), "z": int(mark.position_cm[1]), "height": int(mark.height_cm), "surface_id": str(mark.surface_id)}
		var landing: Dictionary = CarriedItems.spot(level, str(thrown.to))
		var flight := LowGravity.slowed(level, int(thrown.flight_ticks))
		# The mark's own reach is a head start.
		var ran := Reach.quickest(sim, sim.active_slot, Vector2(landing.position_cm[0], landing.position_cm[1]), str(landing.surface_id), int(thrown.catch_cm), flight + 90)
		print("    %s %s: flies %d ticks, the quickest run there takes %s" % [stage_id, thrown.id, flight, str(ran) if ran >= 0 else "over %d" % (flight + 90)])
		if str(thrown.id) in Space._own(_key, "FRIEND", []): _check(ran < 0 or ran - int(mark.radius_cm) / 8 >= flight + CLEAR, "%s can't be caught by whoever threw it" % thrown.id)
		else: _check(ran >= 0 and ran + SLACK <= flight, "%s can be caught by whoever threw it" % thrown.id)

## A level's STUCK plan: into the corner it names, played from the stage's start or put there ("from"), and out again.
func _stuck(key: String, stage_id: String, begin: Dictionary) -> void:
	var plan: Dictionary = Space._own(key, "STUCK", {})[stage_id]
	var from: Dictionary = plan.get("from", {})
	var level: Dictionary = Registry.definition(key).duplicate(true)
	var put := func(at: Array) -> Dictionary: return {"x": at[0], "z": at[1], "height": int((level.islands + level.bridges).filter(func(top: Dictionary) -> bool: return str(top.id) == at[2])[0].height_cm), "surface_id": at[2]}
	begin = begin.duplicate(true)
	for slot: String in from.get("players", {}): begin.players[slot] = put.call(from.players[slot])
	for item: String in from.get("items", {}):
		begin.mechanisms.items[item] = put.call(from.items[item]).merged({"holder": "", "spot": ""})
		for stage: Dictionary in level.stages: stage.get("item_starts", {}).erase(item)
	var turns: Array = []
	for list: Array in plan.turns:
		var play: RefCounted = Play.turn(key, stage_id, turns, begin.duplicate(true), {}, level)
		var problem: String = Play.steps(play.sim, list)
		# A turn after the first is handed back once its memory is over (tests/chapter_witness.gd).
		if not turns.is_empty():
			for _tick in range(play.sim.duration_limit()):
				if play.sim.finished or play.sim.can_pass(): break
				play.sim.step({})
			if problem.is_empty() and play.sim.can_pass(): play.sim.pass_turn()
		var handed: bool = play.sim.can_commit() if turns.is_empty() else bool(play.sim.passed)
		_check(problem.is_empty() and handed, "%s turn %d of the way out of a corner plays: %s %s" % [stage_id, turns.size() + 1, problem, play.sim.commit_reason()])
		if not problem.is_empty() or not handed: return
		turns.append(play.sim.export_recording())
		var on: Array = play.sim.snapshot().players.values().map(func(player: Dictionary) -> String: return str(player.surface_id))
		if turns.size() == int(plan.get("at", 0)): _check(on.all(func(id: String) -> bool: return id == str(plan.on)), "%s reaches the corner, both on %s: %s" % [stage_id, plan.on, on])
		if turns.size() == plan.turns.size(): _check(on.all(func(id: String) -> bool: return id == str(plan.out)), "%s gets back out, both on %s: %s" % [stage_id, plan.out, on])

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
