extends SceneTree
## Pips bonk (core/physical/pip_contact.gd), on Relay Isles' floors with its west bridge
## as it is (130 cm, room for two), narrow (64 cm) and as a row of stones:
## - a live pip that walks into the other stops there with one bonk, and slides or
##   pushes nowhere however long the stick is held;
## - the friend's replay always gets its way: the live pip steps aside where two fit,
##   and is knocked off a narrow bridge or a stone, which ends the turn as a fall does;
## - a turn plays back exactly as it was played, from a fresh start or the kept one,
##   the live pip's own bonks included (runtime.gd walk_cuts);
## - standing still where your turn starts is always safe;
## - a stage ends with the pips side by side on its goal, which has room for both in every
##   level, and one that opens from an old finish inside each other opens with them apart;
## - under the rules a level pins (rooms, saves and runs from before) it plays as it always did.
## test_pip_bonk_routes_* plays every level through with them.
const Registry = preload("res://services/chapter_registry.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")
const HopPath = preload("res://core/physical/hop_path.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
const Refusals = preload("res://presentation/barrier_refusals.gd")
const Journey = preload("res://services/relay_journey.gd")
const Witness = preload("res://tests/chapter_witness.gd")
const Routes = preload("res://tests/pip_bonk_routes.gd")
const KEY := "relay-isles@3"
const BRIDGE := "west-relay"
const EAST := {"move_x": 1.0}
const WEST := {"move_x": -1.0}
const SOUTH := {"move_z": 1.0}
const NORTH := {"move_z": -1.0}
## A free lane along the west isle's near side.
const LANE := -150
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	Registry.new_runs_bonk = true # chapter_witness.gd keeps the recorded fixtures' rules (recorded_rules.gd).
	_widths()
	_solo_rules()
	_walks_into_friend()
	_steps_aside()
	_wide_bridge()
	_narrow_bridge()
	_stones()
	_at_the_goal()
	_finishes_apart()
	_opens_apart()
	_starts_safe()
	_carries_on()
	_plays_back()
	_earlier_versions()
	print("PIP BONK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A solo run started before keeps its rules on the updated app; a new one, or a start over, bonks.
func _solo_rules() -> void:
	var level := Registry.definition(KEY)
	var old := int(level.simulation_version)
	var path := "user://pip-bonk-solo-%s.json" % Crypto.new().generate_random_bytes(8).hex_encode()
	Registry.new_runs_bonk = false
	var before := Journey.new(path, null, KEY)
	before.load_data()
	var turn: Dictionary = Witness._json(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/relay-isles-v3-relay-a.json")))
	_check(before.simulation_version() == old and before.accept_recording(turn), "A run from before saves its turn (%s)" % before.last_error)
	Registry.new_runs_bonk = true
	var after := Journey.new(path, null, KEY)
	after.load_data()
	_check(not after.read_only and after.simulation_version() == old and after.create_live_simulation().simulation_version == old, "The updated app plays it on under the rules it began with")
	_check(after.fork_from_stage(0) and after.simulation_version() == _rules(level), "Started over, it bonks")
	var fresh := Journey.new(path + ".new", null, KEY)
	fresh.load_data()
	_check(fresh.simulation_version() == _rules(level), "A new run bonks")
	DirAccess.remove_absolute(path)

func _check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(message)
	print("FAIL: " + message)

## The level with its west bridge `width` cm wide (0: as authored), stones when `hop`.
static func _level(width: int = 0, hop: bool = false) -> Dictionary:
	var level := Registry.definition(KEY)
	for bridge: Dictionary in level.bridges:
		if bridge.id != BRIDGE: continue
		if width > 0: bridge.rect_cm = [bridge.rect_cm[0], -width / 2, bridge.rect_cm[2], width / 2]
		if hop: bridge["hop"] = "stone"
	return level

## The first stage with the pips put down at p0 and p1 ([x, z]) and the west bridge open.
static func _opening(level: Dictionary, p0: Array, p1: Array) -> Dictionary:
	var checkpoint := Catalog.initial_checkpoint(level)
	checkpoint.mechanisms.latched_bridges = [BRIDGE]
	var at := {"p0": p0, "p1": p1}
	for slot: String in at:
		var surface := BRIDGE
		for island: Dictionary in level.islands:
			if int(at[slot][0]) > int(island.rect_cm[0]) and int(at[slot][0]) < int(island.rect_cm[2]): surface = str(island.id)
		checkpoint.players[slot] = {"x": int(at[slot][0]), "z": int(at[slot][1]), "height": 0, "surface_id": surface}
	checkpoint.checkpoint_hash = Catalog.checkpoint_hash(checkpoint)
	return checkpoint

## Turn 1 (p0 live) or, after `chain`, the next one.
static func _begin(level: Dictionary, opening: Dictionary, chain: Array = [], rules: int = 0) -> RefCounted:
	var sim: RefCounted = Registry.simulation_script(KEY).new()
	sim.simulation_version = rules if rules > 0 else _rules(level)
	sim._reset_trusted(level, str(level.stages[0].id), opening, {} if chain.is_empty() else chain[-1], "a" if chain.is_empty() else "b", chain.slice(0, maxi(0, chain.size() - 1)))
	return sim

## The rules a new run of `level` plays: the ones it pins, with pips that bonk.
static func _rules(level: Dictionary) -> int:
	return OpenControls.BONKS[int(level.simulation_version)]

## Holds `input` for `count` ticks; the bonks heard, as ["<tick> <event>"].
static func _hold(sim: RefCounted, input: Dictionary, count: int) -> Array:
	var heard: Array = []
	for _tick in range(count):
		if sim.finished: break
		sim.step(input)
		for event: String in sim._events:
			if event.begins_with("bonk:"): heard.append(event)
	return heard

static func _at(sim: RefCounted, slot: String) -> Vector2i:
	return PipContact.at(sim._players[slot])

static func _turn(sim: RefCounted) -> Dictionary:
	return JSON.parse_string(JSON.stringify(sim.export_recording()))

func _widths() -> void:
	_check(PipContact.narrow_routes(_level()).is_empty() and PipContact.narrow_routes(_level(64)).keys() == [BRIDGE], "Only the 64 cm bridge has no room for two")
	_check(PipContact.narrow_routes(_level(64, true)).is_empty(), "A row of stones is one pip a stone, not a narrow bridge")
	for key: String in Registry.offered_keys():
		var pinned := int(Registry.definition(key).simulation_version)
		_check(Registry.supported_rules(key) == [pinned, OpenControls.BONKS[pinned]] and Registry.preferred_rules(key) == OpenControls.BONKS[pinned], "%s plays under the rules it pins and starts new runs where pips bonk" % key)
		_check(PipContact.on(OpenControls.BONKS[pinned]) and not PipContact.on(pinned), "Only the later number is the rule (%s)" % key)

func _walks_into_friend() -> void:
	var level := _level()
	for way: Array in [[EAST, [-500, LANE], [-400, LANE]], [WEST, [-300, LANE], [-400, LANE]], [SOUTH, [-400, LANE], [-400, LANE + 100]]]:
		var sim := _begin(level, _opening(level, way[1], way[2]))
		var heard := _hold(sim, way[0], 40)
		var stood := _at(sim, "p0")
		_check(heard == ["bonk:into:p0"], "Holding the stick into a friend bonks once (%s)" % [heard])
		_check(_at(sim, "p1") == Vector2i(way[2][0], way[2][1]) and stood.distance_to(_at(sim, "p1")) >= PipContact.BODY_CM and stood.distance_to(_at(sim, "p1")) < PipContact.BODY_CM + 8, "It stops against the friend, who never moves (%s, %s)" % [stood, _at(sim, "p1")])
		_check(_hold(sim, {"move_x": -float(way[0].get("move_x", 0.0)), "move_z": -float(way[0].get("move_z", 0.0))}, 4).is_empty() and _hold(sim, way[0], 10) == ["bonk:into:p0"], "Step away and it can bonk again")
	# Askew it stops too: no slide round the friend.
	var askew := _begin(level, _opening(level, [-500, LANE - 10], [-400, LANE]))
	_hold(askew, EAST, 12)
	var held := _at(askew, "p0")
	_hold(askew, EAST, 20)
	_check(_at(askew, "p0") == held and held.y == LANE - 10, "It never slides round the friend (%s)" % held)
	# Past a shoulder there is no bonk.
	var past := _begin(level, _opening(level, [-500, LANE + PipContact.SHOULDER_CM], [-400, LANE]))
	_check(_hold(past, EAST, 25).is_empty() and _at(past, "p0").x == -300, "A pip a shoulder to the side walks past")
	# A stop against the friend is no wall or edge to show.
	_check(not past.save_world().has("touching") and askew.save_world().get("touching") == true, "The world says while the pips touch")

## Turn 1: p0 waits, then walks east along the lane, past where p1 will stand.
func _friend_turn(level: Dictionary, p0: Array, p1: Array, input: Dictionary, wait: int, walk: int) -> Array:
	var opening := _opening(level, p0, p1)
	var first := _begin(level, opening)
	_hold(first, {}, wait)
	_check(_hold(first, input, walk).is_empty(), "The friend's own turn meets nobody")
	return [opening, _turn(first), _at(first, "p0")]

func _steps_aside() -> void:
	var level := _level()
	for side: int in [-6, 0, 6]:
		var played := _friend_turn(level, [-600, LANE], [-450, LANE + 80], EAST, 20, 30)
		var second := _begin(level, played[0], [played[1]])
		second._players.p1.z = LANE + side
		var heard := _hold(second, {}, 50)
		_check(heard == ["bonk:aside:p1"], "The friend's walk into you is one bonk (%s)" % [heard])
		_check(_at(second, "p0") == played[2] and second._drowned.is_empty() and not second.finished, "The friend walks its whole way and you never fall")
		_check(absi(_at(second, "p1").y - LANE) >= PipContact.SHOULDER_CM and absi(_at(second, "p1").y - LANE) < PipContact.BODY_CM and _at(second, "p1").x == -450, "You end just clear of its way (%s)" % _at(second, "p1"))
	# Against the island's edge the free side is the other one.
	var played := _friend_turn(level, [-600, -200], [-450, 0], EAST, 20, 30)
	var edge := _begin(level, played[0], [played[1]])
	edge._players.p1.z = -205
	_hold(edge, {}, 50)
	_check(edge._drowned.is_empty() and _at(edge, "p1").y > -200 and _at(edge, "p0") == played[2], "At an edge you step to the side with ground (%s)" % _at(edge, "p1"))

func _wide_bridge() -> void:
	var level := _level()
	var played := _friend_turn(level, [-330, 0], [-600, 0], EAST, 20, 40)
	var second := _begin(level, played[0], [played[1]])
	second._players.p1.merge({"x": -160, "z": 0, "surface_id": BRIDGE}, true)
	_check(_hold(second, {}, 60) == ["bonk:aside:p1"] and second._drowned.is_empty() and str(second._players.p1.surface_id) == BRIDGE and _at(second, "p0") == played[2], "On a bridge with room for two you step aside on it")

func _narrow_bridge() -> void:
	var level := _level(64)
	for way: Array in [[EAST, [-330, 0], [-600, 0]], [WEST, [0, 0], [200, 0]]]:
		var played := _friend_turn(level, way[1], way[2], way[0], 20, 40)
		# Standing on it as the friend comes: knocked off.
		var second := _begin(level, played[0], [played[1]])
		second._players.p1.merge({"x": -160, "z": 4, "surface_id": BRIDGE}, true)
		var heard := _hold(second, {}, 60)
		_check(heard == ["bonk:off:p1"] and second.finished and str(second._drowned.get("slot", "")) == "p1" and not second.can_commit(), "On a narrow bridge you are knocked off and the turn ends (%s, %s)" % [heard, second._drowned])
		_check(second._drowned.get("bonked") == [-160, 32 + PipContact.SHOULDER_CM], "Over the side you stood on (%s)" % [second._drowned.get("bonked")])
		# Walking at the friend as it comes the other way is the same.
		var meet := _begin(level, played[0], [played[1]])
		meet._players.p1.merge({"x": -100 if way[0] == EAST else -220, "z": 0, "surface_id": BRIDGE}, true)
		_hold(meet, {}, 28)
		var met := _hold(meet, WEST if way[0] == EAST else EAST, 40)
		_check("bonk:off:p1" in met and meet.finished, "Meeting it head on there knocks you off (%s)" % [met])
	# Walking into a friend who stands there: a bonk, and you both stay.
	var parked := _begin(level, _opening(level, [-330, 0], [-160, 0]))
	_check(_hold(parked, EAST, 60) == ["bonk:into:p0"] and parked._drowned.is_empty() and not parked.finished and _at(parked, "p1") == Vector2i(-160, 0), "Walking into a friend on a narrow bridge only bonks")

func _stones() -> void:
	var level := _level(96, true)
	var row: Dictionary = HopPath.rows_for(level, "pip-bonk-stones")[0]
	var stone: Array = row.stones[row.stones.size() / 2]
	var middle := (int(stone[0]) + int(stone[1])) / 2
	var played := _friend_turn(level, [-330, 0], [-600, 0], EAST, 20, 90)
	_check(int(played[2].x) > -68, "The friend hops the whole row (%s)" % played[2])
	var second := _begin(level, played[0], [played[1]])
	second._players.p1.merge({"x": middle, "z": 0, "surface_id": BRIDGE}, true)
	var heard := _hold(second, {}, 110)
	_check(heard == ["bonk:off:p1"] and second.finished and str(second._drowned.get("slot", "")) == "p1", "The friend's hop onto your stone knocks you off it (%s, %s)" % [heard, second._drowned])
	# You at a stone they stand on: a bonk, and you stay on yours.
	var parked := _begin(level, _opening(level, [-330, 0], [middle, 0]))
	parked._players.p1.surface_id = BRIDGE
	var bonks := _hold(parked, EAST, 120)
	_check(bonks == ["bonk:into:p0"] and not parked.finished and _at(parked, "p0").x < int(stone[0]), "Hopping at a friend's stone only bonks (%s, %s)" % [bonks, _at(parked, "p0")])

func _at_the_goal() -> void:
	# The goal's plate at [12, 160] (Relay Isles' first stage): p1 on its half, p0 walks in over it.
	var level := _level()
	var goal: Array = level.stages[0].goal.position_cm
	var opening := _opening(level, [int(goal[0]) + 180, int(goal[1])], [200, -100])
	var first := _begin(level, opening)
	_hold(first, {}, 20)
	_hold(first, WEST, 40)
	var second := _begin(level, opening, [_turn(first)])
	var half: Array = [int(goal[0]) + 8, int(goal[1])] if second._near_goal({"x": int(goal[0]) + 8, "z": int(goal[1]), "surface_id": "relay"}, "p1") else [int(goal[0]) - 8, int(goal[1])]
	second._players.p1.merge({"x": half[0], "z": half[1], "surface_id": "relay"}, true)
	_check(second._near_goal(second._players.p1, "p1"), "The live pip waits on its half of the goal")
	_hold(second, {}, 70)
	_check(second._near_goal(second._players.p1, "p1") and second._drowned.is_empty() and _at(second, "p0") == _at(first, "p0"), "The friend walking in never moves you off the goal (%s)" % [_at(second, "p1")])

## The friend's replay walks in to where you wait on the goal: you make room on your half, then the stage ends.
func _finishes_apart() -> void:
	var key := "high-and-low@3"
	var level := Registry.definition(key)
	var goal: Dictionary = level.stages[1].goal
	var middle := Vector2i(int(goal.position_cm[0]), int(goal.position_cm[1]))
	var comes: String = _stage(key, level, 1, [middle.x - 60, middle.y], str(goal.surface_id), [middle.x + 60, middle.y]).active_slot
	var waits := "p1" if comes == "p0" else "p0"
	var side := -1 if comes == "p0" else 1
	var spots := {comes: [middle.x + side * 150, middle.y], waits: [middle.x - side * 4, middle.y + 104]}
	var turns: Array = []
	for number in range(2):
		var sim := _stage(key, level, 1, spots.p0, str(goal.surface_id), spots.p1, turns)
		if number == 0:
			_hold(sim, {}, 20)
			_hold(sim, EAST if comes == "p0" else WEST, 18)
			turns = [_turn(sim)]
			_check(sim._at_goal(comes), "The friend ends on its half (%s)" % _at(sim, comes))
			continue
		_hold(sim, NORTH, 13)
		_check(sim._at_goal(waits), "You wait on yours (%s)" % _at(sim, waits))
		_hold(sim, {}, 40)
		_check(sim.complete and sim._at_goal("p0") and sim._at_goal("p1") and _at(sim, "p0").distance_to(_at(sim, "p1")) >= PipContact.BODY_CM, "The stage ends with both on the goal, side by side (%s, %s, %s)" % [sim.complete, _at(sim, "p0"), _at(sim, "p1")])

## Every level on offer, every stage: its goal has room for both, and it opens from
## the goal before with both pips on one spot.
func _opens_apart() -> void:
	for key: String in Registry.offered_keys():
		var level := Registry.definition(key)
		for index in range(level.stages.size()):
			var goal: Dictionary = level.stages[index].get("bell", level.stages[index].goal)
			var name := "%s/%s" % [key, level.stages[index].id]
			var at: Array = goal.position_cm
			var ending := _stage(key, level, index, at, str(goal.surface_id), at)
			for slot: String in ["p0", "p1"]:
				var other := "p1" if slot == "p0" else "p0"
				for pip: String in ["p0", "p1"]: ending._players[pip].merge({"x": int(at[0]) + (8 if pip == "p1" else -8) * int(pip == other), "z": int(at[1])}, true)
				_check(not ending._clear_spot(slot, PipContact.BODY_CM, true).is_empty(), "%s's goal has room for %s beside its friend" % [name, slot])
			if index + 1 == level.stages.size(): continue
			var opened := _stage(key, level, index + 1, at, str(goal.surface_id), at)
			var places := [_at(opened, "p0"), _at(opened, "p1")]
			_check(places[0].distance_to(places[1]) >= PipContact.BODY_CM and opened.world_hash() == _stage(key, level, index + 1, at, str(goal.surface_id), at).world_hash(), "The stage after %s opens with the pips apart, always at the same spots (%s)" % [name, places])
			for way: Dictionary in [EAST, WEST, SOUTH, NORTH]:
				_check(_hold(_stage(key, level, index + 1, at, str(goal.surface_id), at), way, 1).is_empty(), "Nobody bonks on the first step after %s" % name)

## `key`'s stage `index` opened with its pips at p0 and p1 ([x, z]) on `surface`: its first turn, or the one after `chain`.
static func _stage(key: String, level: Dictionary, index: int, p0: Array, surface: String, p1: Array, chain: Array = []) -> RefCounted:
	var checkpoint := Registry.initial_checkpoint(key)
	checkpoint.stage_index = index
	checkpoint.next_stage_id = level.stages[index].id
	var height := 0
	for floor: Dictionary in level.islands + level.bridges:
		if str(floor.id) == surface: height = int(floor.get("height_cm", 0))
	checkpoint.players.p0 = {"x": int(p0[0]), "z": int(p0[1]), "height": height, "surface_id": surface}
	checkpoint.players.p1 = {"x": int(p1[0]), "z": int(p1[1]), "height": height, "surface_id": surface}
	var sim: RefCounted = Registry.simulation_script(key).new()
	sim.simulation_version = _rules(level)
	sim._reset_trusted(level, str(checkpoint.next_stage_id), checkpoint, {} if chain.is_empty() else chain[-1], "a" if chain.is_empty() else "b", chain.slice(0, maxi(0, chain.size() - 1)))
	return sim

## The friend bonked into you where you stood: its replay goes round you there again while
## you stand still, and stops at the same spot when you have gone.
func _starts_safe() -> void:
	for narrow: bool in [false, true]:
		var level := _level(64 if narrow else 0)
		var spot := [-160, 0] if narrow else [-400, LANE]
		var opening := _opening(level, [int(spot[0]) - 170, spot[1]], spot)
		var first := _begin(level, opening)
		var own := _hold(first, EAST, 40)
		_check(own == ["bonk:into:p0"] and first.walk_cuts().size() > 1, "The friend walked into you in its own turn")
		var stopped := _at(first, "p0")
		_hold(first, WEST, 6)
		_hold(first, EAST, 12)
		var record := _turn(first)
		var still := _begin(level, opening, [record])
		var heard := _hold(still, {}, 60)
		_check(heard == ["bonk:into:p0", "bonk:into:p0"] and _at(still, "p1") == Vector2i(spot[0], spot[1]) and not still.finished, "Standing still is safe, and its bonks show again (%s)" % [heard])
		var gone := _begin(level, opening, [record])
		var moved := _hold(gone, EAST if narrow else NORTH, 60)
		_check(_at(gone, "p0") == stopped and _at(still, "p0") == stopped and moved.is_empty(), "With you gone its replay still stops where it stopped (%s, %s)" % [_at(gone, "p0"), stopped])

## A pip carrying something keeps it through a bonk (first-steps@2's second stage: its seed).
func _carries_on() -> void:
	var key := "first-steps@2"
	var level := Registry.definition(key)
	var checkpoint := Registry.initial_checkpoint(key)
	checkpoint.stage_index = 1
	checkpoint.next_stage_id = level.stages[1].id
	checkpoint.players.p0 = {"x": 230, "z": 20, "height": 160, "surface_id": "loft"}
	checkpoint.players.p1 = {"x": 330, "z": 20, "height": 160, "surface_id": "loft"}
	checkpoint.checkpoint_hash = Catalog.checkpoint_hash(checkpoint)
	var sim: RefCounted = Registry.simulation_script(key).new()
	sim.simulation_version = _rules(level)
	sim._reset_trusted(level, str(checkpoint.next_stage_id), checkpoint, {}, "a", [])
	sim._mechanisms.items["seed"] = CarriedItems.held(sim.active_slot)
	var heard := _hold(sim, EAST if sim.active_slot == "p0" else WEST, 20)
	_check(heard == ["bonk:into:" + str(sim.active_slot)] and str(sim._mechanisms.items.seed.holder) == str(sim.active_slot), "It bonks and still holds the seed (%s, %s)" % [heard, sim._mechanisms.items.seed])

func _plays_back() -> void:
	var level := _level()
	var opening := _opening(level, [-600, LANE], [-400, LANE])
	var first := _begin(level, opening)
	_hold(first, EAST, 40)
	var second := _begin(level, opening, [_turn(first)])
	_hold(second, NORTH, 6)
	_hold(second, {}, 40)
	_hold(second, SOUTH, 6)
	_hold(second, WEST, 20)
	for _tick in range(60):
		if second.can_pass(): break
		second.step({})
	second.pass_turn()
	_check(second.passed and not second.walk_cuts().is_empty(), "The second turn bonks and passes (%s, %s, %s)" % [second.passed, second.walk_cuts(), second.commit_reason()])
	var chain := [_turn(first), _turn(second)]
	var ends: Array = []
	for _again in range(2):
		var third := _begin(level, opening, chain)
		ends.append([third.world_hash()])
		_hold(third, {}, 90)
		ends[-1].append(third.world_hash())
	_check(ends[0] == ends[1] and ends[0][0] == chain[1].get("handoff_world_hash", ends[0][0]), "The same turns play the same twice")
	# The real proof, from the turns' kept worlds (a skip) and played whole again.
	var played: Dictionary = Witness.play(KEY, Routes.of(KEY))
	_check(played.error.is_empty(), "%s plays through (%s)" % [KEY, played.error])
	if not played.error.is_empty(): return
	var turns: Array = played.pairs[0].turns
	var starts: Array = []
	for fresh: bool in [false, true]:
		if fresh: MemoryTrace.clear()
		var sim: RefCounted = Registry.simulation_script(KEY).new()
		_check(Registry.reset_simulation(sim, KEY, played.definition, str(played.definition.stages[0].id), played.checkpoints[0], turns[1], "b", {}, [turns[0]]), "The third turn starts (%s)" % sim.error)
		_hold(sim, {}, 60)
		starts.append([sim.world_hash(), sim._friend_cuts])
	_check(starts[0] == starts[1], "The friend's turn starts the same skipped or played again")

## A room, save or run from before keeps passing through.
func _earlier_versions() -> void:
	var level := _level()
	var sim := _begin(level, _opening(level, [-500, LANE], [-400, LANE]), [], int(level.simulation_version))
	_check(_hold(sim, EAST, 25).is_empty() and _at(sim, "p0").x == -300 and sim.walk_cuts().is_empty() and not sim.save_world().has("touching"), "Under the rules the level pins, pips pass through each other as before")
