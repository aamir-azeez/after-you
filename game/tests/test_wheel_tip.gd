extends SceneTree
## The wheel ride's car at the top (core/journey/simulation.gd _advance_tips,
## core/physical/pieces_rules.gd WHEEL_STAY_TICKS and wheel_tip_ticks), played
## on the pieces witness's stage 2 (tests/pieces_witness.gd):
## - a pip that steps off the car inside its window is never tipped, and the
##   car's count starts again for the next pip;
## - a pip that stays is carried over the top and tips off at one exact tick
##   (the window, then the wheel's turn), the turn ending as a drowning does;
##   nobody steps off the car meanwhile;
## - the friend's replay of a pip that stays tips at the same tick, the same
##   record, so the replay matches;
## - a car whose stop shuts (the board let go) before it goes over comes down
##   and the count starts again.
const Simulation = preload("res://core/journey/simulation.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const Witness = preload("res://tests/pieces_witness.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
var checks := 0
var failures := 0
var level: Dictionary

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	MemoryTrace.enabled = false
	level = Witness.definition()
	_numbers()
	_in_time()
	_stays()
	_replay()
	_turned_back()
	print("WHEEL TIP: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _numbers() -> void:
	_check(PiecesRules.WHEEL_STAY_TICKS == 45 and PiecesRules.WHEEL_TIP_DEGREES == 30 and PiecesRules.wheel_tip_ticks() == 32, "The window is 1.5 s of ticks and the turn 30 degrees at the lift's pace: %d, %d, %d" % [PiecesRules.WHEEL_STAY_TICKS, PiecesRules.WHEEL_TIP_DEGREES, PiecesRules.wheel_tip_ticks()])
	var falls: Dictionary = level.stages[1]
	_check(falls.platforms[0].get("tips") == "wheel-high" and not falls.platforms[1].has("tips"), "The wheel ride's platform tips at its high stop, the punt's does not: %s" % [falls.platforms])
	_check(PiecesRules.problems(level).is_empty(), "A tipping platform is sound: %s" % [PiecesRules.problems(level)])

## A pip rides up to the loft, the board held by the other, and the tick the car
## stands at rest at the top with it on (the stay's first).
func _rider() -> Array:
	var sim := _sim({"p0": _at(150, 1560, "bank", 0)})
	_walk(sim, [150, 1650])
	sim._players.p1 = _at(250, 1520, "bank", 0)
	var arrived := -1
	for step in range(400):
		if sim.finished: break
		sim.step({})
		if arrived < 0 and int(sim._tips.get("wheel", {}).get("stay", 0)) == 1: arrived = int(sim.tick)
	return [sim, arrived]

func _in_time() -> void:
	var sim := _sim({"p0": _at(150, 1560, "bank", 0)})
	_walk(sim, [150, 1650])
	sim._players.p1 = _at(250, 1520, "bank", 0)
	var stay := 0
	while int(sim._tips.get("wheel", {}).get("stay", 0)) < 1 and stay < 120:
		sim.step({})
		stay += 1
	_check(sim._players.p0.surface_id == "wheel-high" and int(sim._tips.wheel.stay) == 1, "The car arrives at the top with the pip on it and the count starts: %s %s" % [sim._players.p0, sim._tips])
	for step in range(PiecesRules.WHEEL_STAY_TICKS - 10): sim.step({})
	_check(int(sim._tips.wheel.stay) == PiecesRules.WHEEL_STAY_TICKS - 9 and int(sim._tips.wheel.over) == 0 and sim._drowned.is_empty(), "Inside the window nothing has begun: %s" % [sim._tips])
	_walk(sim, [150, 1750])
	_check(sim._players.p0.surface_id == "loft" and int(sim._players.p0.height) == 96 and sim._drowned.is_empty() and not sim.finished, "Getting off in time sets the pip on the loft: %s" % [sim._players.p0])
	sim.step({})
	_check(sim._tips.is_empty(), "With nobody on the car its count is gone: %s" % [sim._tips])
	for step in range(PiecesRules.WHEEL_STAY_TICKS + PiecesRules.wheel_tip_ticks() + 30): sim.step({})
	_check(sim._drowned.is_empty() and not sim.finished and sim._players.p0.surface_id == "loft", "And it is never tipped afterwards")

func _stays() -> void:
	var run := _rider()
	var sim: Simulation = run[0]
	var arrived: int = run[1]
	# The first tick of the stay, as the world counts it (one before the step's return).
	var tip_tick: int = arrived - 1 + PiecesRules.WHEEL_STAY_TICKS + PiecesRules.wheel_tip_ticks() - 1
	_check(arrived > 0 and sim.finished and sim._drowned.get("tipped") == "wheel" and sim._drowned.slot == "p0", "A pip that stays is tipped off the car: %s" % [sim._drowned])
	_check(int(sim._drowned.tick) == tip_tick and int(sim.tick) == tip_tick + 1, "It tips at the exact tick: window %d plus the turn %d from tick %d is %d (got %s, now %d)" % [PiecesRules.WHEEL_STAY_TICKS, PiecesRules.wheel_tip_ticks(), arrived, tip_tick, sim._drowned.get("tick"), sim.tick])
	_check(sim._drowned.route == "wheel-high" and ("drowned:p0" in sim._events or "fell:p0" in sim._events) and "tipped:wheel" in sim._events, "It ends as a drowning does, over the car's stop: %s %s" % [sim._drowned, sim._events])
	_check(sim.snapshot().drowned == sim._drowned and int(sim.snapshot().tips.wheel.over) == PiecesRules.wheel_tip_ticks(), "The snapshot names who tipped and how far the car went over: %s" % [sim.snapshot().get("tips")])
	# One tick before the end nothing has happened; nobody can step off once it is over the top.
	var before := _sim({"p0": _at(150, 1560, "bank", 0)})
	_walk(before, [150, 1650])
	before._players.p1 = _at(250, 1520, "bank", 0)
	var go := 0
	while int(before._tips.get("wheel", {}).get("stay", 0)) < 1 and go < 120:
		before.step({})
		go += 1
	for step in range(PiecesRules.WHEEL_STAY_TICKS + 2): before.step({})
	_check(int(before._tips.wheel.over) == 3 and before._drowned.is_empty(), "Three ticks over the top the car is still carrying: %s" % [before._tips])
	_walk(before, [150, 1750])
	_check(before._players.p0.surface_id == "wheel-high" and before._drowned.is_empty(), "Nobody steps off a car the wheel is carrying over: %s" % [before._players.p0])

func _replay() -> void:
	# A friend's turn: a pip walks into the car at the bank and waits there.
	var first := _sim({"p0": _at(150, 1560, "bank", 0)})
	_walk(first, [150, 1650])
	for step in range(5): first.step({})
	var recording := first.export_recording()
	# Replayed beside a live pip that then stands on the gate board: the memory
	# is carried up and, staying, tips off, the same way as a live pip does.
	var replay := _sim({"p0": _at(150, 1560, "bank", 0), "p1": _at(100, 1300, "bank", 0)}, recording, "b")
	for step in range(40): replay.step({})
	_check(replay._players.p0.surface_id == "wheel-low", "The replayed pip steps into the car at the bank: %s" % [replay._players.p0])
	_walk(replay, [250, 1520])
	var arrived := -1
	for step in range(400):
		if replay.finished: break
		replay.step({})
		if arrived < 0 and int(replay._tips.get("wheel", {}).get("stay", 0)) == 1: arrived = int(replay.tick) - 1
	_check(replay.finished and replay._drowned.get("tipped") == "wheel" and replay._drowned.slot == "p0", "The friend's replay of a pip that stayed tips it: %s" % [replay._drowned])
	_check(int(replay._drowned.get("tick", -1)) == arrived + PiecesRules.WHEEL_STAY_TICKS + PiecesRules.wheel_tip_ticks() - 1, "At the exact tick the rule gives, %d: %s" % [arrived + PiecesRules.WHEEL_STAY_TICKS + PiecesRules.wheel_tip_ticks() - 1, replay._drowned])
	# The same replay played again lands on the same state, tick for tick.
	var again := _sim({"p0": _at(150, 1560, "bank", 0), "p1": _at(100, 1300, "bank", 0)}, recording, "b")
	for step in range(40): again.step({})
	_walk(again, [250, 1520])
	for step in range(400):
		if again.finished: break
		again.step({})
	_check(again._drowned == replay._drowned and again.state_hash() == replay.state_hash(), "And it plays out the same each time")

func _turned_back() -> void:
	var sim := _sim({"p0": _at(150, 1560, "bank", 0)})
	_walk(sim, [150, 1650])
	sim._players.p1 = _at(250, 1520, "bank", 0)
	var go := 0
	while int(sim._tips.get("wheel", {}).get("stay", 0)) < 1 and go < 120:
		sim.step({})
		go += 1
	for step in range(30): sim.step({})
	sim._players.p1 = _at(100, 1300, "bank", 0)
	sim.step({})
	_check(sim._tips.is_empty() and sim._players.p0.surface_id == "wheel-low", "The board let go, the car comes down and the count is gone: %s %s" % [sim._players.p0, sim._tips])
	for step in range(PiecesRules.WHEEL_STAY_TICKS + PiecesRules.wheel_tip_ticks()): sim.step({})
	_check(sim._drowned.is_empty() and not sim.finished, "A car at the bottom never tips")

func _sim(players: Dictionary, prior: Dictionary = {}, role: String = "a") -> Simulation:
	var checkpoint := Catalog.initial_checkpoint(level)
	checkpoint.next_stage_id = "falls"
	for slot: String in players: checkpoint.players[slot] = players[slot]
	var sim := Simulation.new()
	sim.simulation_version = 20
	sim._reset_trusted(level, "falls", checkpoint, prior, role, [])
	return sim

static func _at(x: int, z: int, surface: String, height: int) -> Dictionary:
	return {"x": x, "z": z, "surface_id": surface, "height": height}

static func _walk(sim: Simulation, to: Array) -> void:
	for axis in range(2):
		var key := "x" if axis == 0 else "z"
		for tick in range(300):
			var gap := int(to[axis]) - int(sim._players[sim.active_slot][key])
			if absi(gap) <= 1 or sim.finished: break
			var before := int(sim._players[sim.active_slot][key])
			var input := {"move_x": 0.0, "move_z": 0.0}
			input["move_" + key] = clampf(float(gap) / 8.0, -1.0, 1.0)
			sim.step(input)
			if int(sim._players[sim.active_slot][key]) == before and tick > 3: break

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
		print("FAIL: " + label)
