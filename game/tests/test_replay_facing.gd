extends SceneTree
## A replayed pip faces the way it moves on every tick, as a live one does, and a
## fall that ended its turn leaves nothing behind on it (kit/drowning.gd clear):
## on the pieces witness's falls stage (tests/pieces_witness.gd) with the wheel's tip-off,
## - a friend's turn replayed as the memory beside a live pip: its drawn facing follows
##   where it walks, tick by tick, the same as when it was the live pip;
## - a pip tipped off the car and drawn falling, then the turn tried again (the stage
##   shown from its start): the spirit is upright and faces its walk again, not the
##   way it fell.
const World = preload("res://presentation/journey_world.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const Witness = preload("res://tests/pieces_witness.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
const DT := 1.0 / 30.0
var checks := 0
var failures := 0
var level: Dictionary

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	MemoryTrace.enabled = false
	level = Witness.definition()
	var world: Node3D = World.new()
	root.add_child(world)
	world.set_process(false)
	await world.load_level(level)
	await world.show_stage(level.stages[1])
	var route := [[150, 1650], [300, 1650], [300, 1560], [150, 1560], [150, 1650]]
	var first := _sim({"p0": _at(150, 1560, "bank", 0)})
	_walk_path(first, route)
	for step in range(5): first.step({})
	var recording := first.export_recording()
	# The live walk, then the same turn as the friend's replay beside a pip standing still.
	_follows(world, _sim({"p0": _at(150, 1560, "bank", 0)}), route, "p0", "live walk")
	_follows(world, _sim({"p0": _at(150, 1560, "bank", 0), "p1": _at(100, 1300, "bank", 0)}, recording, "b"), [], "p0", "replay")
	# A pip left on the car tips off; the turn is tried again, or the next one played, mid-fall.
	_tip_off(world)
	_check(_upright(world, "p0"), "After the tip-off and a try again the spirit stands upright and level: %s" % [world.actors.p0.rotation])
	_follows(world, _sim({"p0": _at(150, 1560, "bank", 0)}), route, "p0", "next turn")
	_follows(world, _sim({"p0": _at(150, 1560, "bank", 0), "p1": _at(100, 1300, "bank", 0)}, recording, "b"), [], "p0", "replay after the tip-off")
	print("REPLAY FACING: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _upright(world: Node3D, slot: String) -> bool:
	var actor: Node3D = world.actors[slot]
	return actor.rotation.length() < 0.001 and actor.scale.is_equal_approx(Vector3.ONE)

## The car's stay, the tip and a few drawn frames of the fall, then the stage shown
## again from its start (try again) and the world run a moment.
func _tip_off(world: Node3D) -> void:
	var sim := _sim({"p0": _at(150, 1560, "bank", 0)})
	_walk_path(sim, [[150, 1650]])
	sim._players.p1 = _at(250, 1520, "bank", 0)
	world.present(sim.snapshot(), true)
	var rolled := false
	for step in range(400):
		if sim.finished: break
		sim.step({})
		world.present(sim.snapshot(), false)
		world._process(DT)
		rolled = rolled or absf(world.actors.p0.rotation.z) > 0.01
	_check(sim.finished and sim._drowned.has("tipped") and rolled, "The pip tips off the car and is drawn rolled")
	for frame in range(40):
		world.present(sim.snapshot(), false)
		world._process(DT)
	_check(not _upright(world, "p0"), "Mid-fall the spirit is toppled: %s" % [world.actors.p0.rotation])
	world.present(_sim({"p0": _at(150, 1560, "bank", 0)}).snapshot(), true)
	for frame in range(4): world._process(DT)

## Steps `sim` (the live pip through `route`, a replayed one by its recording), each tick
## shown and a frame drawn, and whether the drawn spirit turned toward its way on the
## walking frames (its facing, in the spirit's own frame, as its way is).
func _follows(world: Node3D, sim: Simulation, route: Array, slot: String, label: String) -> bool:
	world.present(sim.snapshot(), true)
	var actor: Node3D = world.actors[slot]
	var last := actor.position
	var moved := 0
	var wrong := 0
	var points := route.duplicate()
	var axis := 0
	for step in range(600):
		if sim.finished: break
		var input := {}
		if not points.is_empty():
			var key := "x" if axis == 0 else "z"
			var gap := int((points[0] as Array)[axis]) - int(sim._players[sim.active_slot][key])
			if absi(gap) <= 1:
				axis += 1
				if axis == 2:
					axis = 0
					points.pop_front()
			else:
				input = {"move_x": 0.0, "move_z": 0.0}
				input["move_" + key] = clampf(float(gap) / 8.0, -1.0, 1.0)
		sim.step(input)
		world.present(sim.snapshot(), false)
		world._process(DT)
		var travel := Vector3(actor.position.x - last.x, 0.0, actor.position.z - last.z)
		last = actor.position
		if travel.length() / DT > 0.5:
			moved += 1
			if absf(angle_difference(actor.facing.rotation.y, atan2(travel.x, travel.z))) > 0.9: wrong += 1
	var okay := moved > 10 and wrong <= moved / 10
	_check(okay, "%s: facing followed the walk on %d of %d walking frames" % [label, moved - wrong, moved])
	return okay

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

static func _walk_path(sim: Simulation, points: Array) -> void:
	for to: Array in points:
		for axis in range(2):
			var key := "x" if axis == 0 else "z"
			for tick in range(300):
				var gap := int(to[axis]) - int(sim._players[sim.active_slot][key])
				if absi(gap) <= 1 or sim.finished: break
				var input := {"move_x": 0.0, "move_z": 0.0}
				input["move_" + key] = clampf(float(gap) / 8.0, -1.0, 1.0)
				sim.step(input)

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
		print("FAIL: " + label)
	else: print("ok: " + label)
