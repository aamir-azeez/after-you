extends SceneTree
## Cabins on a wheel (core/physical/pieces_rules.gd "rim", StageBlocks.big_wheel), the one shared test of the path, on a
## small low gravity witness never registered:
##
##   ground (0 cm) with the crank that winds it on; the wheel's bottom cabin at its edge; the ledge (300 cm) by the cabin
##   on the right, with a crank that winds it back
##
## - the numbers: every place on a rim lands on its whole degree, the way round, a ride that starts and stops slowly and
##   never runs backward or leaps;
## - the wheel's data is sound, and a stop off the rim is a problem;
## - played: a held crank sends every cabin round, all of them on the rim and evenly apart at every tick; whoever stands in
##   one goes with it exactly, steps off only once it is there, and an item left in it comes too;
## - held, it stops at every place a while and goes on; let go, it finishes the way it is on; two cranks against each other
##   hold it still; the other crank winds it back;
## - sent by a tapped crank instead, another tap on the way rolls on without a stop;
## - a jump off a moving cabin leaves from where the cabin is;
## - three turns with rides in them replay exactly, with and without the kept world, a turn that ends mid-ride too.
const Simulation = preload("res://core/journey/simulation.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
const Proof = preload("res://core/physical/two_pair_proof.gd")
const RADIUS := 300
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	MemoryTrace.enabled = false
	_numbers()
	_data()
	_ridden()
	_wound()
	_rolled()
	_leapt()
	_replayed()
	print("RIM RIDE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _numbers() -> void:
	_check([0, 9000, 18000, 27000].map(func(angle: int) -> Vector2i: return PiecesRules.rim_point(RADIUS, angle)) == [Vector2i(300, 0), Vector2i(0, 300), Vector2i(-300, 0), Vector2i(0, -300)], "The quarters are exact")
	var off := 0.0
	for angle in range(0, 36000, 37):
		var point := PiecesRules.rim_point(RADIUS, angle)
		off = maxf(off, Vector2(point).distance_to(Vector2.from_angle(deg_to_rad(angle / 100.0)) * RADIUS))
	_check(off < 0.8, "Every point is within a centimetre of the circle's own (%.2f cm)" % off)
	_check(PiecesRules.rim_sweep(27000, 0, 1) == 9000 and PiecesRules.rim_sweep(27000, 0, -1) == -27000 and PiecesRules.rim_sweep(0, 27000, 0) == -9000 and PiecesRules.rim_sweep(500, 500, 1) == 0, "It goes round the way it turns, or the shorter way")
	for rolling: bool in [false, true]:
		var ticks := PiecesRules.rim_ticks(9000, RADIUS, rolling)
		var was := 0
		var fastest := 0
		var steps: Array = []
		for done in range(ticks + 1):
			var now := PiecesRules.rim_done(9000, done, ticks, rolling)
			_quiet(now >= was, "It never runs backward")
			fastest = maxi(fastest, now - was)
			steps.append(now - was)
			was = now
		_check(was == 9000 and steps[-1] <= 10 and (rolling or steps[1] <= 10), "It ends there and slows down first%s: %d ticks" % [", rolling in" if rolling else " and starts slowly", ticks])
		_check(absi(fastest * RADIUS * 314 / 1800000 - PiecesRules.RIM_CM_A_SECOND / 30) <= 1, "It goes no faster than its pace (%d hundredths of a degree a tick)" % fastest)
	for degree in range(0, 360, 15):
		var at := PiecesRules.rim_point(RADIUS, degree * 100)
		var stop := {"rect_cm": [at.x - 80, -80, at.x + 80, 80], "height_cm": RADIUS + at.y}
		_quiet(PiecesRules.rim_angle({"centre_cm": [0, RADIUS]}, stop) == degree * 100, "A stop at %d degrees is found there" % degree)

func _data() -> void:
	var written := source()
	_check(StageBlocks.problems(written).is_empty(), "The wheel's blocks have no problems: %s" % [StageBlocks.problems(written)])
	var level := _level()
	_check(PiecesRules.problems(level).is_empty(), "Its cabins are sound: %s" % [PiecesRules.problems(level)])
	_check(level.stages[0].platforms.size() == 4 and level.stages[0].platforms[0].rim.centre_cm == [0, RADIUS], "Four cabins on one wheel")
	var off := level.duplicate(true)
	off.bridges[1].height_cm = 320
	_check(PiecesRules.problems(off).any(func(found: String) -> bool: return "not on its rim" in found), "A stop off the rim is a problem")
	for count: int in [3, 6, 8]:
		var other := StageBlocks.big_wheel(_spec().merged({"count": count}, true))
		var bridges: Dictionary = {}
		for bridge: Dictionary in other.bridges: bridges[bridge.id] = bridge
		var found: Array = []
		for cabin: Dictionary in other.blocks: found.append_array(PiecesRules._rim_problems({"id": cabin.id, "stops": cabin.stops.keys(), "rim": cabin.rim}, bridges))
		_check(found.is_empty(), "A wheel of %d cabins is sound too: %s" % [count, found])

func _ridden() -> void:
	var level := _level()
	level.items = [{"id": "cup", "at": "seat"}]
	level.item_spots = [{"id": "seat", "surface_id": "wheel-0-0", "position_cm": [40, 40], "height_cm": 0}]
	var sim := _sim(level, {"p0": _at(-300, 240, "ground"), "p1": _at(-20, 10, "wheel-0-0")})
	sim.step({})
	_check(bool(sim._routes["wheel-0-1"]) and not bool(sim._routes["wheel-0-0"]), "Standing at the crank sends the cabins to their next places")
	sim._players.p0 = _at(-200, 200, "ground")
	var ticks := int(sim._decks["wheel-0"].ticks)
	var was := LowGravity.actual(sim, "p1")
	var slip := 0
	var apart := 0
	var leap := 0
	var gone := 0
	while int(sim._decks["wheel-0"].done) < ticks:
		sim.step({})
		gone += 1
		var decks: Array = sim._platforms.map(func(entry: Array) -> Vector2i: return _hangs(sim, entry))
		for index in range(4):
			slip = maxi(slip, absi(roundi(Vector2(decks[index]).length()) - RADIUS))
			var across: Vector2i = decks[index] + decks[(index + 2) % 4]
			apart = maxi(apart, maxi(absi(across.x), absi(across.y)))
		var rider := LowGravity.actual(sim, "p1")
		_quiet(Vector2i(rider.x + 20, rider.y - RADIUS) == decks[0] and rider.z == 10, "The rider stands on its spot in the cabin at tick %d: %s in %s" % [gone, rider, decks[0]])
		leap = maxi(leap, maxi(absi(rider.x - was.x), absi(rider.y - was.y)))
		was = rider
	_check(gone == ticks, "The ride takes %d ticks" % ticks)
	_check(slip <= 1 and apart <= 1, "Every cabin stays on the rim, across from its opposite (%d and %d cm off)" % [slip, apart])
	_check(leap <= PiecesRules.RIM_CM_A_SECOND / 30 + 2, "The rider never leaps: %d cm in a tick at most" % leap)
	_check(LowGravity.actual(sim, "p1") == Vector3i(280, 300, 10), "It gets out at the side, 3 m up: %s" % [LowGravity.actual(sim, "p1")])
	var item: Dictionary = sim._mechanisms.items.cup
	_check(str(item.surface_id) == "wheel-0-1" and int(item.x) == 340 and int(item.height) == 300, "The item left in it came too: %s" % [item])
	# Stepping off, from the pip's own turn.
	var off := _sim(_level(), {"p0": _at(60, 0, "wheel-0-0"), "p1": _at(-300, 240, "ground")})
	off.step({})
	off._players.p1 = _at(-200, 200, "ground")
	while off._decks.has("wheel-0"):
		off.step({"move_x": 1.0})
		if off._decks.has("wheel-0") and int(off._decks["wheel-0"].done) < ticks - 30: _quiet(str(off._players.p0.surface_id) == "wheel-0-1", "Nobody steps off on the way: %s" % [off._players.p0])
	for _tick in range(20): off.step({"move_x": 1.0})
	_check(str(off._players.p0.surface_id) == "ledge", "Once there, it steps onto the ledge: %s" % [off._players.p0])

func _wound() -> void:
	var sim := _sim(_level(), {"p0": _at(-300, 240, "ground"), "p1": _at(0, 0, "wheel-0-0")})
	sim.step({})
	var ticks := int(sim._decks["wheel-0"].ticks)
	for _tick in range(ticks): sim.step({})
	var rest := 0
	while LowGravity.actual(sim, "p1") == Vector3i(300, 300, 0) and rest < 200:
		sim.step({})
		rest += 1
	_check(absi(rest - PiecesRules.RIM_REST_TICKS) <= 4, "Held, it waits %d ticks at a stop and goes on" % rest)
	sim._players.p0 = _at(-200, 200, "ground")
	for _tick in range(400): sim.step({})
	_check(LowGravity.actual(sim, "p1") == Vector3i(0, 600, 0) and sim._decks.is_empty(), "Let go, it gets where it was going and stays: %s" % [LowGravity.actual(sim, "p1")])
	sim._players.p0 = {"x": 640, "z": -100, "surface_id": "ledge", "height": 300}
	for _tick in range(ticks): sim.step({})
	_check(LowGravity.actual(sim, "p1") == Vector3i(300, 300, 0), "The crank on the ledge winds it back: %s" % [LowGravity.actual(sim, "p1")])
	var still := _sim(_level(), {"p0": _at(-300, 240, "ground"), "p1": {"x": 640, "z": -100, "surface_id": "ledge", "height": 300}})
	for _tick in range(60): still.step({})
	_check(still._decks.is_empty() and bool(still._routes["wheel-0-0"]), "Wound both ways at once it stays where it is")

func _rolled() -> void:
	var sim := _sim(_tapped(), {"p0": _at(-300, 200, "ground"), "p1": _at(0, 0, "wheel-0-0")})
	sim.step({})
	sim.step({"interact": true})
	for _tick in range(40): sim.step({})
	var was := LowGravity.actual(sim, "p1")
	sim.step({"interact": true})
	var leap := 0
	for _tick in range(400):
		var now := LowGravity.actual(sim, "p1")
		leap = maxi(leap, maxi(absi(now.x - was.x), absi(now.y - was.y)))
		was = now
		if sim._decks.is_empty(): break
		sim.step({})
	_check(leap <= PiecesRules.RIM_CM_A_SECOND / 30 + 2 and was == Vector3i(0, 600, 0), "A second tap on the way rolls on over the side to the top: %s, %d cm a tick at most" % [was, leap])

func _leapt() -> void:
	var sim := _sim(_level(), {"p0": _at(0, 0, "wheel-0-0"), "p1": _at(-300, 240, "ground")})
	sim.step({})
	while int(LowGravity.actual(sim, "p0").y) < 200: sim.step({})
	var from := LowGravity.actual(sim, "p0")
	sim.step({"jump": true})
	var top := 0
	for _tick in range(40):
		sim.step({})
		top = maxi(top, int(sim._players.p0.height))
	_check(from.y >= 200 and top >= from.y + 100 and top <= from.y + 100 + 32, "A jump off a moving cabin leaves from where it is, squat and all: %d, up to %d" % [from.y, top])

func _replayed() -> void:
	var level := _level()
	var begin := Catalog.initial_checkpoint(level)
	begin.players.p1 = {"x": -20, "z": 10, "surface_id": "wheel-0-0", "height": 0}
	begin.players.p0 = {"x": -200, "z": 240, "surface_id": "ground", "height": 0}
	var turns: Array = []
	# Orange winds and lets go while the wheel still goes; teal rides, walks in the cabin and jumps out of it; orange winds on.
	for list: Array in [[[{}, 20], [{"move_x": -1.0}, 14], [{}, 160], [{"move_x": 1.0}, 14], [{}, 10]], [[{"move_x": 0.4}, 60], [{}, 40], [{"move_z": 0.3}, 30], [{"jump": true}, 1], [{"move_x": -0.5}, 150]], [[{}, 60], [{"move_x": -1.0}, 14], [{}, 145]]]:
		var sim := Simulation.new()
		sim.packed_recordings = true
		sim.simulation_version = 20
		sim._reset_trusted(level, "wheel", begin.duplicate(true), {} if turns.is_empty() else turns.back(), "a" if turns.is_empty() else "b", turns.slice(0, maxi(0, turns.size() - 1)))
		for step: Array in list:
			for _tick in range(int(step[1])): sim.step(step[0])
		turns.append(JSON.parse_string(JSON.stringify(sim.export_recording())))
	var proof := Proof.new(Catalog, Simulation, 20, Simulation.CURRENT_SIMULATION_VERSION)
	for index in range(turns.size()):
		for kept: bool in [true, false]:
			MemoryTrace.enabled = kept
			MemoryTrace.clear()
			var checked: Dictionary = proof._verify_raw(level, turns[index], begin, turns[index - 1] if index > 0 else {}, turns.slice(0, maxi(0, index - 1)))
			_check(checked.valid, "Turn %d replays exactly, kept world %s (%s)" % [index + 1, kept, checked.get("error", "")])
	MemoryTrace.enabled = false

## Where cabin `entry`'s deck hangs now, from the axle.
static func _hangs(sim: RefCounted, entry: Array) -> Vector2i:
	for stop: Dictionary in entry[1]:
		if not bool(sim._routes[stop.id]): continue
		var deck: Array = sim._deck_now(entry, stop)
		return Vector2i(int(deck[0]) + 80, int(deck[2]) - RADIUS)
	return Vector2i.ZERO

static func _spec() -> Dictionary:
	return {"id": "wheel", "centre": [0, 0], "height": RADIUS, "radius": RADIUS, "size": [160, 160], "count": 4, "first": 270, "winds": [{"when": {"pad_id": "crank"}, "turn": 1}, {"when": {"pad_id": "back"}, "turn": -1}], "from": "ground", "to": "ledge"}

## The witness. Never registered.
static func source() -> Dictionary:
	var wheel := StageBlocks.big_wheel(_spec())
	return {"schema_version": 7, "simulation_version": 20, "id": "rim-ride-witness", "version": 1, "premium": false,
		"turn_limits": {"a_ticks": 1200, "b_ticks": 1200},
		"starts": {"p0": {"position_cm": [-300, 200], "height_cm": 0, "surface_id": "ground"}, "p1": {"position_cm": [-200, 200], "height_cm": 0, "surface_id": "ground"}},
		"props": [], "stairs": [], "bridges": wheel.bridges,
		"islands": [{"id": "ground", "rect_cm": [-400, 80, 400, 400], "height_cm": 0}, {"id": "ledge", "rect_cm": [380, -200, 700, 80], "height_cm": 300}],
		"stages": [{"id": "wheel", "version": 1, "first_player_slot": "p0", "kind": "route_endpoint", "controls": [], "levers": [], "pressure_pads": [], "ball_pads": [],
			"gates": [], "source_policy": {"kind": "route_endpoint", "when": {}}, "goal_policy": {"kind": "ring", "when": {}},
			"goal": {"id": "lamp", "position_cm": [600, -60], "surface_id": "ledge", "height_cm": 300, "radius_cm": 40},
			"receiver_route_cm": [[600, -60]], "receiver_action_ticks": 2,
			"blocks": [{"block": "pad", "id": "crank", "at": [-300, 240], "surface": "ground", "owner": "p0"}, {"block": "pad", "id": "back", "at": [640, -100], "surface": "ledge", "owner": "p0", "height": 300}] + wheel.blocks}]}

## The same wheel sent by a crank tapped from one stop to the next, always the same way round.
static func _tapped() -> Dictionary:
	var written := source()
	for block: Dictionary in written.stages[0].blocks:
		if block.block != "platform": continue
		block.rim = {"centre_cm": block.rim.centre_cm, "turn": 1}
		for stop: String in block.stops: block.stops[stop] = {"control_id": "dial", "value": stop.right(1)}
	written.stages[0].blocks.append({"block": "selector", "id": "dial", "at": [-300, 200], "surface": "ground", "owner": "p0", "values": ["0", "1", "2", "3"], "initial": "0"})
	var level := PiecesRules.pin(StageBlocks.expand(written), {"wheel": 4})
	level["gravity"] = "low"
	return level

static func _level() -> Dictionary:
	var level := PiecesRules.pin(StageBlocks.expand(source()), {"wheel": 4})
	level["gravity"] = "low"
	return level

static func _sim(level: Dictionary, players: Dictionary) -> Simulation:
	var checkpoint := Catalog.initial_checkpoint(level)
	checkpoint.next_stage_id = "wheel"
	for slot: String in players: checkpoint.players[slot] = players[slot]
	var sim := Simulation.new()
	sim.simulation_version = 20
	sim._reset_trusted(level, "wheel", checkpoint, {}, "a", [])
	return sim

static func _at(x: int, z: int, surface: String) -> Dictionary:
	return {"x": x, "z": z, "surface_id": surface, "height": 0}

func _quiet(okay: bool, label: String) -> void:
	if not okay: _check(false, label)

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
		print("FAIL: " + label)
