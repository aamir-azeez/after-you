extends SceneTree
## A House for Two@2 and Rolling Home@2 (rules 21): a crossing is open only while
## its control holds it (core/physical/runtime.gd _close_slowly, _after_move).
## - Let go, it warns, keeps its floor for the grace, then shuts; a pip still on it
##   steps off if it touches a bank and falls if not, live and in a replay.
## - A pip that walked across and is shut in stays shut in: its turn ends, the room's
##   turns save and load, and a later turn frees it.
## - A stage's end keeps no crossing but the one the next stage has no other way to do
##   without (stage_catalog.gd carried_crossings), and leaves no ball on one that goes.
## - No pip outruns a crossing it let go itself, and no ball rolls onto one that is
##   closing, so no turn leaves the pips or the ball where nobody can undo it.
## test_let_go_versions.gd holds the published levels' new versions, which play the same way.
const Registry = preload("res://services/chapter_registry.gd")
const Catalog = preload("res://core/cooperative/stage_catalog.gd")
const Runtime = preload("res://core/physical/runtime.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Walk = preload("res://tests/cooperative_witness.gd")
const HOUSE := "a-house-for-two@2"
const ROLLING := "rolling-home@2"
const Witness = preload("res://tests/chapter_witness.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const Navigation = preload("res://core/cooperative/navigation.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
const Coordinator = preload("res://services/relay_room_coordinator.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const Server = preload("res://tests/open_turns_server.gd")
const ROOT := "user://crossings-let-go"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const IDLE := {}
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_lets_go()
	_steps_off()
	_replay_falls()
	_nobody_outruns([HOUSE, ROLLING], 14)
	_ball_keeps_its_footing()
	for case: Dictionary in SHUT_IN: _shut_in(case)
	_stage_ends()
	for key: String in ROOMS: await _room(key, ROOMS[key], ROOM_FLOOR[key])
	for key: String in [HOUSE, ROLLING]: await _warns(key)
	print("CROSSINGS LET GO: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL: " + message)
	return ok

## The opening of stage `index` with the pips and the ball put down for a test:
## players {slot: [x, z, surface]}, ball [x, z, surface], controls {id: value}.
func _placed(key: String, index: int, players: Dictionary, ball: Array = [], kept: Array = [], levers: Dictionary = {}, controls: Dictionary = {}) -> Dictionary:
	var level := Registry.definition(key)
	var checkpoint: Dictionary = Registry.initial_checkpoint(key)
	checkpoint.stage_index = index
	checkpoint.next_stage_id = level.stages[index].id
	for slot: String in players:
		var floors: Array = level.islands.filter(func(island: Dictionary) -> bool: return island.id == players[slot][2])
		checkpoint.players[slot] = {"x": players[slot][0], "z": players[slot][1], "height": int(floors[0].height_cm) if not floors.is_empty() else 0, "surface_id": players[slot][2]}
	if not ball.is_empty(): checkpoint.mechanisms.props[str(level.props[0].id)].merge({"x": ball[0], "z": ball[1], "surface_id": ball[2]}, true)
	checkpoint.mechanisms.latched_bridges = kept.duplicate()
	checkpoint.mechanisms.levers = levers.duplicate()
	if not controls.is_empty(): checkpoint.mechanisms.controls.merge(controls, true)
	checkpoint.checkpoint_hash = Catalog.checkpoint_hash(checkpoint)
	return checkpoint

## A turn begun from `checkpoint` over `chain` (the stage's turns so far, oldest first).
func _begin(key: String, checkpoint: Dictionary, chain: Array = []) -> RefCounted:
	var level := Registry.definition(key)
	var sim: RefCounted = Registry.simulation_script(key).new()
	sim.simulation_version = int(level.simulation_version)
	sim._reset_trusted(level, str(checkpoint.next_stage_id), checkpoint, {} if chain.is_empty() else chain[-1], "a" if chain.is_empty() else "b", chain.slice(0, maxi(0, chain.size() - 1)))
	return sim

func _hold(sim: RefCounted, input: Dictionary, count: int) -> void:
	for _tick in range(count): sim.step(input)

static func _way(x: float, z: float) -> Dictionary:
	return {"move_x": x, "move_z": z}

## The step each level's stage has: [key, stage, step, crossing, off (a walk off the step, away from the crossing)].
const STEPS := [
	[HOUSE, 1, "hall-step", "lower-hall-passage", [1.0, 0.0]],
	[ROLLING, 0, "shore-step", "shore-middle", [-1.0, 0.0]],
	[ROLLING, 1, "far-step", "far-home", [-1.0, 0.0]],
]

static func _route(level: Dictionary, id: String) -> Dictionary:
	return (level.bridges + level.stairs).filter(func(route: Dictionary) -> bool: return route.id == id)[0]

## A friend on a held bridge falls when the step is let go, live and in the replay.
func _lets_go() -> void:
	for row: Array in STEPS:
		var level := Registry.definition(row[0])
		var step: Dictionary = level.stages[row[1]].pressure_pads[0]
		var rect: Array = _route(level, row[3]).rect_cm
		var on: Array = [(int(rect[0]) + int(rect[2])) / 2, (int(rect[1]) + int(rect[3])) / 2, row[3]]
		var opening := _placed(row[0], row[1], {"p0": [step.position_cm[0], step.position_cm[1], step.surface_id], "p1": on})
		var sim := _begin(row[0], opening)
		sim.active_slot = "p0"
		sim.memory_slot = "p1"
		_hold(sim, IDLE, 3)
		_check(bool(sim._routes[row[3]]), "%s: a pip on %s holds %s open" % [row[0], row[2], row[3]])
		var began := -1
		var shut := -1
		for _tick in range(80):
			sim.step(_way(row[4][0], row[4][1]))
			if "closing:" + str(row[3]) in sim._events: began = sim.tick
			if not bool(sim._routes[row[3]]):
				shut = sim.tick
				break
		_check(began > 0 and shut > began, "%s: let go, %s warns, then shuts (%d to %d)" % [row[0], row[3], began, shut])
		_check(str(sim._drowned.get("slot", "")) == "p1" and sim._drowned.has("sky") and sim.finished and not sim.can_commit(), "%s: the friend standing on %s falls and the turn is not kept (%s)" % [row[0], row[3], sim._drowned])

## A pip that still touches the bank as its bridge shuts steps back onto it.
func _steps_off() -> void:
	var opening := _placed(ROLLING, 1, {"p0": [902, -30, "far-bank"], "p1": [968, 0, "far-home"]})
	var sim := _begin(ROLLING, opening)
	sim.active_slot = "p0"
	sim.memory_slot = "p1"
	_hold(sim, IDLE, 2)
	_hold(sim, _way(-1.0, 0.0), 40)
	_check(not bool(sim._routes["far-home"]) and str(sim._players.p1.surface_id) == "far-bank" and sim._drowned.is_empty() and not sim.finished, "A pip at the bridge's very end steps back onto its bank (%s)" % [sim._players.p1])

## The friend stopped on the bridge in its own turn: let go of the step this turn and its
## replay falls, which ends the turn unkept, as in every open turns level.
func _replay_falls() -> void:
	var first := _begin(ROLLING, _placed(ROLLING, 0, {"p0": [-362, -20, "shore"], "p1": [-300, 100, "shore"]}))
	var opening: Dictionary = first._checkpoint
	_hold(first, IDLE, 5)
	var second := _begin(ROLLING, opening, [_json(first.export_recording())])
	Witness._play(second, [["walk", [-300, 30]], ["walk", [-160, 30]], ["wait", 60], ["walk", [-20, 90]]])
	second.pass_turn()
	_check(second.passed and str(second._players.p1.surface_id) == "middle", "The friend crosses while the step is held (%s)" % second.commit_reason())
	var third := _begin(ROLLING, opening, [_json(first.export_recording()), _json(second.export_recording())])
	_hold(third, _way(-1.0, 0.0), 90)
	_check(str(third._drowned.get("slot", "")) == "p1" and third._drowned.has("sky") and not third.keeps_draft() and third.commit_reason() == Runtime.FELL_FRIEND, "The friend's replay falls when its bridge is let go (%s, %s)" % [third._drowned, third.commit_reason()])

## For every crossing and everything that can let it go, the far bank is further than a pip
## gets before it shuts: from a step (off its rim), from the ball's pad (the pip that pushes
## the ball off stands within `pusher` of the middle then), from a lever or a mirror (its
## reach). Measured straight, so no way round is shorter. A control on neither bank counts
## to the further one. `least` controls at least; `both_ways`: crossings either bank opens.
func _nobody_outruns(keys: Array, least: int, both_ways: Array = []) -> void:
	# Ball and pip touch at 32 cm, the ball is at most a tick past its pad's 36 cm, and the push goes away from the pip.
	var pusher := ceili(Vector2(36 + Runtime.MOVE_PER_TICK, 32).length())
	var seen := 0
	for key: String in keys:
		var level := Registry.definition(key)
		for stage: Dictionary in level.stages:
			for gate: Dictionary in stage.gates:
				var ids := _causes(gate, stage)
				var routes: Array = (level.bridges + level.stairs).filter(func(one: Dictionary) -> bool: return one.id == gate.route_id and one.from_surface != one.to_surface)
				if routes.is_empty() or gate.route_id in both_ways: continue
				for field: String in ["pressure_pads", "ball_pads", "levers", "controls"]:
					for from: Dictionary in stage.get(field, []):
						if from.id not in ids: continue
						var lets_go: int = int(from.radius_cm)
						if field == "pressure_pads": lets_go += Runtime.MOVE_PER_TICK
						elif field == "ball_pads": lets_go = pusher
						elif from.has("solid"): lets_go = int(from.solid.radius_cm) + Runtime.PLAYER_RADIUS + int(from.solid.reach_cm)
						var reach: int = lets_go + Runtime.MOVE_PER_TICK * (Runtime.BALL_GRACE_TICKS - 1) + Runtime.PLAYER_RADIUS
						var apart := 0
						for island: Dictionary in level.islands:
							if island.id not in [routes[0].from_surface, routes[0].to_surface]: continue
							var rect: Array = island.rect_cm
							var x := int(from.position_cm[0])
							var z := int(from.position_cm[1])
							apart = maxi(apart, int(Vector2(x - clampi(x, rect[0], rect[2]), z - clampi(z, rect[1], rect[3])).length()))
						seen += 1
						_check(apart > reach, "%s %s: a pip letting go of %s cannot get over %s before it shuts (%d cm, it gets %d)" % [key, stage.id, from.id, gate.route_id, apart, reach])
	_check(seen >= least, "Every gate's controls were measured (%d)" % seen)

## The ids a gate listens to, however deep; for a light, every mirror it may run over.
static func _causes(when: Variant, stage: Dictionary) -> Array:
	var ids: Array = []
	if when is Array:
		for part: Variant in when: ids.append_array(_causes(part, stage))
	elif when is Dictionary:
		for name: String in when:
			if name == "signal_id": ids.append_array(stage.optical_field.mirrors.map(func(mirror: Dictionary) -> String: return mirror.id))
			elif name in ["pad_id", "ball_pad_id", "lever_id", "control_id"]: ids.append(str(when[name]))
			elif when[name] is Dictionary or when[name] is Array: ids.append_array(_causes(when[name], stage))
	return ids

## The ball never rolls off its pad onto the bridge its own weight holds, and one whose rim
## lies over a bridge that is let go sits back on its bank, where a pip can still push it.
func _ball_keeps_its_footing() -> void:
	var pushed := _begin(ROLLING, _placed(ROLLING, 1, {"p0": [1230, 0, "home"], "p1": [900, 150, "far-bank"]}, [1176, 0, "home"]))
	pushed.active_slot = "p0"
	pushed.memory_slot = "p1"
	_hold(pushed, IDLE, 2)
	_hold(pushed, _way(-1.0, 0.0), 40)
	var ball: Dictionary = pushed._mechanisms.props["round-ball"]
	_check(str(ball.surface_id) == "home" and bool(pushed._routes["far-home"]) and pushed._closing.is_empty(), "Pushed at the bridge it holds open, the ball stops at the bank and the bridge stays (%s)" % ball)
	var rim := _begin(ROLLING, _placed(ROLLING, 1, {"p0": [902, -30, "far-bank"], "p1": [1400, 150, "home"]}, [954, 20, "far-bank"]))
	rim.active_slot = "p0"
	rim.memory_slot = "p1"
	_hold(rim, IDLE, 2)
	_hold(rim, _way(-1.0, 0.0), 40)
	ball = rim._mechanisms.props["round-ball"]
	var whole := Navigation.at(rim.level, rim._routes, {}, ball, int(ball.x), int(ball.z), "p0", 20, false)
	_check(not bool(rim._routes["far-home"]) and str(ball.surface_id) == "far-bank" and not whole.is_empty(), "A ball with its rim over a bridge that goes sits whole on its bank (%s)" % ball)

## One pip shut in by the other's move, on each side of every crossing. "turns": the first
## pip lets go, the second cannot get out ("floor"), the first opens it again, the second
## walks out ("out"), or the second finds its own way.
const SHUT_IN := [
	{"name": "the workshop, its ball off the entry weight", "key": HOUSE, "stage": 0, "first": [-246, 70, "foyer"], "second": [100, 200, "workshop"], "ball": [-246, 112, "foyer"], "route": "workshop-entry", "floor": "workshop", "out": "foyer",
		"turns": [[["walk", [-246, 150]], ["wait", 20]], [["walk", [60, 112]], ["input", 40, -100, 0, false]], [["wait", 5]], [["walk", [60, 0]], ["tap"], ["walk", [60, 112]], ["walk", [-300, 112]]]]},
	{"name": "the foyer, its lever turned off", "key": HOUSE, "stage": 0, "first": [60, 0, "workshop"], "second": [-300, 112, "foyer"], "ball": [250, 200, "workshop"], "levers": {"workshop-lever": true}, "route": "workshop-entry", "floor": "foyer", "out": "workshop",
		"turns": [[["tap"], ["wait", 30]], [["input", 40, 100, 0, false]], [["tap"], ["wait", 5]], [["walk", [60, 112]]]]},
	{"name": "the loft, the workshop step let go", "key": HOUSE, "stage": 0, "first": [268, -50, "workshop"], "second": [600, -112, "loft"], "ball": [270, -165, "workshop"], "route": "loft-stairs", "floor": "loft", "out": "workshop",
		"turns": [[["walk", [200, 100]], ["wait", 20]], [["input", 60, -100, 0, false]], [["walk", [268, -50]]], [["walk", [600, -112]], ["walk", [290, -112]]]]},
	{"name": "the workshop under the loft, the stairs let go", "key": HOUSE, "stage": 0, "first": [588, -118, "loft"], "second": [200, -112, "workshop"], "ball": [100, 200, "workshop"], "levers": {"stair-top-lever": true}, "route": "loft-stairs", "floor": "workshop", "out": "loft",
		"turns": [[["tap"], ["wait", 30]], [["input", 60, 100, 0, false]], [["tap"], ["wait", 5]], [["walk", [600, -150]]]]},
	{"name": "the workshop, the hall step let go", "key": HOUSE, "stage": 1, "first": [570, 50, "lower-hall"], "second": [200, 0, "workshop"], "ball": [100, 200, "workshop"], "route": "lower-hall-passage", "floor": "workshop", "out": "lower-hall",
		"turns": [[["walk", [650, 150]], ["wait", 20]], [["input", 60, 100, 0, false]], [["walk", [570, 50]]], [["walk", [540, -20]]]]},
	{"name": "the sunroom, the ball pushed off its weight", "key": HOUSE, "stage": 1, "first": [792, -20, "lower-hall"], "second": [1100, 0, "sunroom"], "ball": [792, 30, "lower-hall"], "route": "sunroom-entry", "floor": "sunroom", "out": "lower-hall",
		"turns": [[["walk", [792, 60]], ["wait", 20]], [["input", 60, -100, 0, false]], [["walk", [730, 60]], ["walk", [730, 160]], ["walk", [792, 160]], ["walk", [792, 62]], ["wait", 20]], [["walk", [1100, -20]], ["walk", [740, -20]]]]},
	{"name": "the middle island, the shore step let go", "key": ROLLING, "stage": 0, "first": [-362, -20, "shore"], "second": [-40, 0, "middle"], "ball": [-464, 100, "shore"], "route": "shore-middle", "floor": "middle", "out": "shore",
		"turns": [[["walk", [-500, -100]], ["wait", 20]], [["input", 60, -100, 0, false]], [["walk", [-362, -20]]], [["walk", [-300, 40]]]]},
	{"name": "the shore, the ball pushed off the heavy pad", "key": ROLLING, "stage": 0, "first": [-24, -50, "middle"], "second": [-300, 40, "shore"], "ball": [-24, 0, "middle"], "route": "shore-middle", "floor": "shore", "out": "middle",
		"turns": [[["walk", [-24, 30]], ["wait", 20]], [["input", 60, 100, 0, false]], [["walk", [-66, 30]], ["walk", [-66, 120]], ["walk", [-24, 120]], ["walk", [-24, 32]], ["wait", 20]], [["walk", [-300, -40]], ["walk", [-60, -40]]]]},
	{"name": "the far bank, the middle lever turned off", "key": ROLLING, "stage": 0, "first": [10, -40, "middle"], "second": [600, 0, "far-bank"], "ball": [-24, 0, "middle"], "levers": {"middle-lever": true}, "route": "middle-far", "floor": "far-bank", "out": "middle",
		"turns": [[["tap"], ["wait", 30]], [["input", 60, -100, 0, false]], [["tap"], ["wait", 5]], [["walk", [600, 40]], ["walk", [20, 40]]]]},
	{"name": "the home island, the far step let go", "key": ROLLING, "stage": 1, "first": [902, -30, "far-bank"], "second": [1200, 0, "home"], "ball": [600, 100, "far-bank"], "route": "far-home", "floor": "home", "out": "far-bank",
		"turns": [[["walk", [900, -150]], ["wait", 20]], [["input", 60, -100, 0, false]], [["walk", [902, -30]]], [["walk", [930, 30]]]]},
	{"name": "the far bank, the ball pushed off the home pad", "key": ROLLING, "stage": 1, "first": [1176, -50, "home"], "second": [900, 20, "far-bank"], "ball": [1176, 0, "home"], "route": "far-home", "floor": "far-bank", "out": "home",
		"turns": [[["walk", [1176, 30]], ["wait", 20]], [["input", 60, 100, 0, false]], [["walk", [1230, 30]], ["walk", [1230, 130]], ["walk", [1176, 130]], ["walk", [1176, 32]], ["wait", 20]], [["walk", [900, -40]], ["walk", [1150, -40]]]]},
]

func _shut_in(case: Dictionary) -> void:
	var key: String = case.key
	var first := OpenTurns.first_slot(_placed(key, case.stage, {}))
	var second := "p1" if first == "p0" else "p0"
	var opening := _placed(key, case.stage, {first: case.first, second: case.second}, case.get("ball", []), [], case.get("levers", {}), case.get("controls", {}))
	var turns: Array = []
	for index in range(case.turns.size()):
		# Each turn starts as a phone opening the room does: from the turns as saved, nothing kept in memory.
		MemoryTrace.clear()
		var sim := _begin(key, opening, turns)
		var live := str(sim.active_slot)
		# The friend's turn plays beside this one from its start: wait until it is over.
		_waited(sim, index)
		var problem := Witness._play(sim, case.turns[index])
		_waited(sim, index)
		if index > 0: sim.pass_turn()
		var kept: bool = problem.is_empty() and sim._drowned.is_empty() and (sim.can_commit() if index == 0 else bool(sim.passed))
		_check(live == (first if index % 2 == 0 else second) and kept, "%s: turn %d ends as any other (%s %s)" % [case.name, index + 1, sim.commit_reason(), Witness._where(sim)])
		var record := _json(sim.export_recording())
		MemoryTrace.clear()
		var again := _begin(key, opening, turns)
		for input: Dictionary in sim.expand_recording_inputs(record): again._tick(input)
		if index > 0: again.pass_turn()
		_check(Canonical.same(_json(again.export_recording()), record), "%s: turn %d loads and plays back the same" % [case.name, index + 1])
		turns.append(record)
		var at := str(sim._players[second].surface_id)
		if index < 2: _check(not bool(sim._routes[case.route]) and at == case.floor, "%s: %s is shut and the pip stays shut in after turn %d (%s)" % [case.name, case.route, index + 1, at])
		if index == 3: _check(at == case.out, "%s: a later turn frees it (%s)" % [case.name, Witness._where(sim)])

## Stands still until the friend's replay is over, in every turn but a first.
static func _waited(sim: RefCounted, index: int) -> void:
	for _tick in range(900):
		if index == 0 or sim.finished or sim.can_pass(): return
		sim.step({})

## What each stage's end leaves open for the next, and where it leaves the ball.
func _stage_ends() -> void:
	var both := {"workshop-lever": true, "stair-top-lever": true}
	for row: Array in [
		[HOUSE, 0, [270, -165, "workshop"], both, [], "workshop", "House's ball in the workshop: the loft hatch is the next way down, so every crossing shuts"],
		[HOUSE, 0, [-246, 112, "foyer"], {}, ["workshop-entry"], "foyer", "House's ball back on the entry weight: only the entry bridge stays"],
		[HOUSE, 0, [-400, 0, "foyer"], {}, ["workshop-entry"], "foyer", "House's ball back in the foyer, its lever off: the entry bridge stays, or it could never come over"],
		[HOUSE, 0, [-100, 112, "workshop-entry"], both, ["workshop-entry"], "workshop-entry", "House's ball on the entry bridge keeps it"],
		[HOUSE, 0, [-60, -112, "workshop-return"], both, [], "workshop", "House's ball on the return bridge rolls off to the workshop"],
		[ROLLING, 0, [-24, 0, "middle"], {"middle-lever": true}, ["middle-far"], "middle", "Rolling Home keeps the far bridge for its ball and lets the shore bridge go"],
		[HOUSE, 1, [792, 30, "lower-hall"], {}, ["sunroom-entry"], "lower-hall", "The last stage leaves its crossings as they stand"],
	]:
		var level := Registry.definition(row[0])
		var goal: Dictionary = level.stages[row[1]].goal
		var x := int(goal.position_cm[0])
		var z := int(goal.position_cm[1])
		var opening := _placed(row[0], row[1], {"p0": [x - 20, z, goal.surface_id], "p1": [x + 20, z, goal.surface_id]}, row[2], [], row[3])
		var first := _begin(row[0], opening)
		_hold(first, IDLE, 3)
		var last := _begin(row[0], opening, [_json(first.export_recording())])
		_hold(last, IDLE, 5)
		var ball: Dictionary = last._mechanisms.props[str(level.props[0].id)]
		_check(last.complete and Canonical.same(last._mechanisms.latched_bridges, row[4]) and str(ball.surface_id) == row[5], "%s (%s, ball on %s)" % [row[6], last._mechanisms.latched_bridges, ball.surface_id])

## A whole room on two real phones: a friend shut in, the turn sent, both phones restarted
## and every turn checked again, and the way opened again.
const ROOMS := {
	ROLLING: [
		[["walk", [-362, -20]], ["wait", 100]],
		[["walk", [-300, 60]], ["walk", [-300, 30]], ["walk", [-60, 30]], ["walk", [-60, 100]]],
		[["walk", [-500, -100]], ["wait", 20]],
		[["walk", [-50, 0]], ["input", 40, -100, 0, false]],
		[["walk", [-362, -40]]],
	],
	HOUSE: [
		[["walk", [-291, 112]], ["wait", 15]],
		[["walk", [-528, -20]], ["walk", [-212, -20]], ["walk", [-212, 90]], ["walk", [60, 90]], ["walk", [60, 200]]],
		[["walk", [-291, 60]], ["walk", [-246, 60]], ["walk", [-246, 150]], ["wait", 20]],
		[["walk", [60, 112]], ["input", 40, -100, 0, false]],
		[["wait", 5]],
		[["walk", [60, 0]], ["tap"], ["walk", [60, 112]], ["walk", [-150, 112]]],
	],
}
## The floor each room's friend is shut in on.
const ROOM_FLOOR := {ROLLING: "middle", HOUSE: "workshop"}

class Phone:
	extends RefCounted
	var player := ""
	var disk: Dictionary = {}
	var room: RefCounted
	var keys := 0
	func _init(id: String, server: RefCounted) -> void:
		player = id
		open(server)
	func open(server: RefCounted) -> void:
		room = Coordinator.new(server.transport, load_store, save_store, identity, key)
		room.turn_store_root = ROOT
	func identity() -> Dictionary: return {"ready": true, "player_id": player, "epoch": 1}
	func load_store(scope: String) -> Dictionary: return {"ok": true, "found": disk.has(scope), "value": disk.get(scope, {}).duplicate(true)}
	func save_store(scope: String, value: Dictionary) -> Dictionary:
		disk[scope] = JSON.parse_string(JSON.stringify(value))
		return {"ok": true}
	func key() -> String:
		keys += 1
		return "%s-operation-%04d" % [player.left(4), keys]

## `lead`: how many of `turns` play an earlier stage first; the rest go as ROOMS says.
func _room(key: String, turns: Array, floor_id: String, lead: int = 0) -> void:
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player, ROOT)
	var server := Server.new(key, ROOM, HOST, GUEST)
	var phones := {"p0": Phone.new(HOST, server), "p1": Phone.new(GUEST, server)}
	var kept_in := "p1" if lead % 2 == 0 else "p0"
	for index in range(turns.size()):
		MemoryTrace.clear()
		var slot := "p0" if index % 2 == 0 else "p1"
		phones[slot].open(server)
		var room: RefCounted = phones[slot].room
		if not _check(room.bind_room(ROOM) and await room.refresh() and room.my_turn(), "%s: turn %d opens on a restarted phone (%s %s)" % [key, index + 1, room.last_code, room.last_error]): return
		var sim: RefCounted = room.create_live_simulation()
		if not _check(sim != null, "%s: turn %d starts (%s)" % [key, index + 1, room.last_error]): return
		var turn := index - lead
		if turn > 1: _waited(sim, index)
		Witness._play(sim, turns[index])
		if sim.role == "b": _waited(sim, index)
		if sim.role == "b" and not sim.finished: sim.pass_turn()
		if turn in [2, 3]: _check(str(sim._players[kept_in].surface_id) == floor_id and sim._drowned.is_empty(), "%s: the friend is shut in after turn %d (%s)" % [key, index + 1, Witness._where(sim)])
		if index == turns.size() - 1: _check(sim._routes.values().has(true), "%s: a later turn opens the way again" % key)
		if not _check(await room.commit(sim.export_recording()), "%s: turn %d is sent and taken (%s %s, %s)" % [key, index + 1, room.last_code, sim.commit_reason(), Witness._where(sim)]): return
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player, ROOT)

static func _json(value: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(value))

## The world shows every crossing that lets go before it goes: it blinks whole
## (closing_parts), and a stair, which stands on behind its gates once shut, is
## gone only while a pip falls from it. `only`: the crossings to look at, else all.
func _warns(key: String, only: Array = []) -> void:
	var world: Node3D = Registry.world_script(key).new()
	root.add_child(world)
	world.set_process(false)
	var level := Registry.definition(key)
	await world.load_level(level)
	for index in range(level.stages.size()):
		var stage: Dictionary = level.stages[index]
		await world.show_stage(stage)
		var rest: Dictionary = _begin(key, _placed(key, index, {})).snapshot()
		var gated := {}
		for gate: Dictionary in stage.gates:
			if only.is_empty() or gate.route_id in only: gated[str(gate.route_id)] = true
		for id: String in gated:
			var state := rest.duplicate(true)
			state.bridges[id] = true
			for ticks: int in [18, 13]:
				state.route_progress["closing"] = {id: ticks}
				world.present(state)
			var parts: Array = world.closing_parts(id)
			var drawn: Array = []
			for part: Node3D in parts: drawn.append_array(part.find_children("*", "MeshInstance3D", true, false))
			_check(not drawn.is_empty() and drawn.all(func(mesh: MeshInstance3D) -> bool: return not mesh.material_override is BaseMaterial3D or mesh.material_override.albedo_color.a < 0.99), "%s/%s: %s blinks whole before it goes" % [key, stage.id, id])
			state = rest.duplicate(true)
			state.bridges[id] = false
			world.present(state)
			if not level.stairs.any(func(route: Dictionary) -> bool: return route.id == id): continue
			_check(parts[0].visible, "%s/%s: %s stands behind its gates once shut" % [key, stage.id, id])
			state["drowned"] = {"slot": "p0", "route": id, "tick": 1, "fell": true, "sky": true}
			world.present(state)
			_check(not parts[0].visible, "%s/%s: %s is gone from under a pip that falls as it shuts" % [key, stage.id, id])
	world.queue_free()
