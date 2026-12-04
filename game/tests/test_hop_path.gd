extends SceneTree
## The hop path (core/physical/hop_path.gd): a pip on a crossing marked "hop"
## hops from stone to stone and never rests between them or in the water.
## - the layout: whole centimetres, the same every time, small gaps (a quarter to
##   a half of a stone, the end ones half that), stones inside the crossing and
##   apart;
## - the rule in the simulation: holding a direction chains hops, letting go
##   mid-hop lands on the next stone, a turn-around waits for the landing, input
##   that flickers across tick boundaries never leaves a pip off a stone, both
##   pips stand on adjacent stones, a carrier that steps onto a stone drops its item and the turn
##   ends (live and a friend's replay), the stones take both hands (a sign at each foot), a hop with no
##   stone to land on (the crossing shut) falls like any pip that loses its floor;
## - the guard: at the end of every tick, a pip that is not in the air is on a
##   stone top, a landing or the shore, never on the water between stones, and
##   every hop crossing the real levels have is checked the same way;
## - a level without hops pays nothing and its states carry no "hop".
const CarriedItems = preload("res://core/physical/carried_items.gd")
const HandsSigns = preload("res://presentation/kit/hands_signs.gd")
const HopPath = preload("res://core/physical/hop_path.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const JourneyCatalog = preload("res://core/journey/stage_catalog.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const Falls = preload("res://core/journey/the_falls_catalog.gd")
const Marsh = preload("res://core/journey/fog_marsh_catalog.gd")
const Tide = preload("res://core/journey/turn_of_the_tide_v3_catalog.gd")
const TideDressing = preload("res://content/dressing/turn_of_the_tide_v3.gd")
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_layout()
	_levels()
	_edges()
	_rule()
	_flicker()
	_fall()
	_leap()
	_plain()
	print("HOP PATH: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## west island, a 500 cm hop crossing, a middle island, a second hop crossing that stays shut until a pad nobody stands on is held.
func _level() -> Dictionary:
	var level := {
		"id": "hop-witness", "version": 1, "schema_version": 7, "premium": false,
		"simulation_version": OpenControls.PIECES_RULES_VERSION,
		"islands": [
			{"id": "west", "rect_cm": [-300, -60, 0, 60], "height_cm": 0},
			{"id": "middle", "rect_cm": [500, -60, 700, 60], "height_cm": 0},
			{"id": "east", "rect_cm": [1100, -60, 1300, 60], "height_cm": 0},
		],
		"bridges": [
			{"id": "hop-a", "rect_cm": [0, -60, 500, 60], "height_cm": 0, "from_surface": "west", "to_surface": "middle", "hop": "stone"},
			{"id": "hop-b", "rect_cm": [700, -60, 1100, 60], "height_cm": 0, "from_surface": "middle", "to_surface": "east", "hop": "stone"},
		],
		"stairs": [], "drops": [], "props": [],
		"starts": {"p0": {"position_cm": [-200, 0], "surface_id": "west", "height_cm": 0}, "p1": {"position_cm": [-250, -40], "surface_id": "west", "height_cm": 0}},
		"items": [{"id": "pipsport", "at": "post"}],
		"item_spots": [{"id": "post", "surface_id": "west", "position_cm": [-150, 0], "height_cm": 0}],
		"stages": [{"id": "cross", "version": 1, "kind": "journey", "first_player_slot": "p0", "turn_cap": 10,
			"controls": [], "levers": [], "pressure_pads": [{"id": "gate-pad", "surface_id": "east", "position_cm": [1250, 40], "height_cm": 0, "radius_cm": 28}],
			"ball_pads": [], "entry_latch_routes": [],
			"gates": [{"route_id": "hop-a"}, {"route_id": "hop-b", "when": {"pad_id": "gate-pad"}}],
			"source_policy": {"kind": "route_endpoint", "when": {}}, "receiver_action_ticks": 0,
			"goal": {"id": "goal", "surface_id": "middle", "position_cm": [600, 0], "height_cm": 0, "radius_cm": 40},
			"goal_policy": {"kind": "ring", "when": {"item_id": "pipsport", "carried": true}}, "receiver_route_cm": [[600, 0]]}],
	}
	return level

func _sim(level: Dictionary) -> RefCounted:
	var sim := Simulation.new()
	sim.simulation_version = int(level.simulation_version)
	sim._reset_trusted(level, "cross", JourneyCatalog.initial_checkpoint(level), {}, "a")
	return sim

func _layout() -> void:
	for length: int in [96, 180, 400, 500, 650, 700, 1500]:
		var stones := HopPath.layout(0, length, 12345)
		_check(not stones.is_empty() and stones == HopPath.layout(0, length, 12345), "The same crossing lays the same stones (%d cm)" % length)
		var gap := 0
		var reach := 0
		var worst := 0
		var least := 1 << 20
		for stone: Array in stones:
			gap = int(stone[0]) - reach
			if reach > 0: worst = maxi(worst, gap)
			if reach > 0: least = mini(least, gap)
			_check(int(stone[1]) > int(stone[0]), "A stone has a width")
			reach = int(stone[1])
		_check(int(stones[0][0]) >= 0 and reach <= length, "Stones stay inside the crossing (%d cm)" % length)
		if stones.size() > 1: _check(worst <= HopPath.BASE_CM * HopPath.MAX_GAP_PCT / 100 + 1 and least >= HopPath.BASE_CM * HopPath.MIN_GAP_PCT / 100 - 1, "Gaps between stones are small hops: %d..%d at %d cm" % [least, worst, length])
		_check(int(stones[0][0]) <= HopPath.BASE_CM * HopPath.MAX_GAP_PCT / 200 + 1 and length - reach <= HopPath.BASE_CM * HopPath.MAX_GAP_PCT / 200 + 1, "The end stones sit by the banks (%d cm)" % length)
	_check(HopPath.layout(0, 700, 1) != HopPath.layout(0, 700, 2), "Another crossing lays others")
	var widths := {}
	for stone: Array in HopPath.layout(0, 700, 777): widths[int(stone[1]) - int(stone[0])] = true
	_check(widths.size() >= 3, "The stones of a row are not all one width")

## Every hop crossing the real levels have: stones inside the rect, rows found for the sinking stones too.
func _levels() -> void:
	var counts := {}
	for entry: Array in [[Falls.definition(), "the-falls"], [Marsh.definition(), "fog-marsh"], [Tide.definition(), "turn-of-the-tide"]]:
		var rows := HopPath.rows_for(entry[0], str(entry[1]))
		counts[entry[1]] = rows.size()
		for row: Dictionary in rows:
			var rect: Array = row.rect
			for stone: Array in row.stones: _check(int(stone[0]) >= int(rect[int(row.axis)]) and int(stone[1]) <= int(rect[int(row.axis) + 2]), "%s: a stone of %s is inside its crossing" % [entry[1], row.id])
	_check(counts["the-falls"] == 5 and counts["fog-marsh"] == 2 and counts["turn-of-the-tide"] == 3, "The falls' stones (the pool's and the last four), the marsh's two rows and the tide's three are hop rows: %s" % counts)
	# Whatever a world draws as stepping stones is a hop row, so a pip can never walk across drawn stones.
	var tide_hops := HopPath.rows_for(Tide.definition(), "turn-of-the-tide").map(func(row: Dictionary) -> String: return str(row.id))
	for id: String in TideDressing.DATA.decks:
		if str(TideDressing.DATA.decks[id]) == "stones": _check(id in tide_hops, "Tide's stepping stones %s are a hop row, not a plain walkway" % id)

## Walking along a crossing's edge, or on a slant, never gets a pip across without hopping: every tick it is in the
## air or on a stone, a landing or the shore, from the lane's two edges and the middle, however it steers.
func _edges() -> void:
	var level := _level()
	for lane: int in [-40, 0, 40]:
		for slant: float in [0.0, 0.5, -0.5]:
			var sim := _sim(level)
			sim._players.p0 = {"x": -100, "z": lane, "height": 0, "surface_id": "west"}
			sim._players.p1 = {"x": -250, "z": -40, "height": 0, "surface_id": "west"}
			var ok := true
			var air := 0
			for tick in range(260):
				ok = _step(sim, level, {"move_x": 1.0, "move_z": slant}) and ok
				if sim._players.p0.has("hop"): air += 1
				if str(sim._players.p0.surface_id) == "middle": break
			_check(ok and air > 0 and not sim.finished, "Along the lane edge %d on a slant of %.1f a pip only hops across (%d ticks in the air)" % [lane, slant, air])

## Whether the pip is resting where a pip may: not in the air, and on a stone, a landing or the shore.
func _rests(sim: RefCounted, level: Dictionary, slot: String) -> bool:
	var player: Dictionary = sim._players[slot]
	var rows := HopPath.rows_for(level, "hop-witness")
	var row := HopPath.row_at(rows, int(player.x), int(player.z))
	if player.has("hop") or row.is_empty() or str(player.surface_id) != str(row.id): return true
	return HopPath.on_stone(row, int(player.x))

func _step(sim: RefCounted, level: Dictionary, input: Dictionary) -> bool:
	sim.step(input)
	return _rests(sim, level, "p0") and _rests(sim, level, "p1")

func _rule() -> void:
	var level := _level()
	var rows := HopPath.rows_for(level, "hop-witness")
	var stones: Array = rows[0].stones
	# Holding right crosses the whole crossing, hop after hop, never resting between stones.
	var sim := _sim(level)
	var ok := true
	var landed := 0
	var hopped := 0
	var last_stone := -1
	for tick in range(300):
		ok = _step(sim, level, {"move_x": 1.0}) and ok
		var player: Dictionary = sim._players.p0
		if player.has("hop"): hopped += 1
		elif str(player.surface_id) == "hop-a":
			for index in range(stones.size()):
				if int(player.x) >= int(stones[index][0]) and int(player.x) <= int(stones[index][1]) and index != last_stone:
					last_stone = index
					landed += 1
		if str(player.surface_id) == "middle" and int(player.x) > 560: break
	_check(ok and landed == stones.size() and hopped > 0 and str(sim._players.p0.surface_id) == "middle", "Holding right hops the row stone to stone to the far bank (%d stones, landed on %d)" % [stones.size(), landed])
	# Let go mid-hop: the pip lands on the next stone, not in the water, and never goes back.
	sim = _sim(level)
	ok = true
	for tick in range(120):
		ok = _step(sim, level, {"move_x": 1.0}) and ok
		if sim._players.p0.has("hop") and int(sim._players.p0.x) > int(stones[0][1]): break
	var launched := int(sim._players.p0.x)
	_check(sim._players.p0.has("hop") and ok, "A pip that has left a stone is in the air")
	for tick in range(30): ok = _step(sim, level, {}) and ok
	var settled := int(sim._players.p0.x)
	_check(ok and not sim._players.p0.has("hop") and settled > launched and HopPath.on_stone(rows[0], settled) and not HopPath.on_stone(rows[0], launched), "Letting go mid-hop finishes it and lands on the next stone (%d to %d)" % [launched, settled])
	# Turn around mid-hop: the hop goes on, and the pip turns only once it has landed.
	sim = _sim(level)
	for tick in range(120):
		sim.step({"move_x": 1.0})
		if sim._players.p0.has("hop") and int(sim._players.p0.x) > int(stones[1][1]): break
	var before := int(sim._players.p0.x)
	sim.step({"move_x": -1.0})
	_check(int(sim._players.p0.x) > before, "Turning around mid-hop does not turn the hop")
	for tick in range(400):
		sim.step({"move_x": -1.0})
		if int(sim._players.p0.x) < before and not sim._players.p0.has("hop"): break
	_check(not sim._players.p0.has("hop") and int(sim._players.p0.x) < before, "Once landed, the pip turns and hops back")
	# Both pips on adjacent stones: p1 on stone 2 does not stop p0 hopping onto stone 1, nor the reverse.
	sim = _sim(level)
	sim._players.p1 = {"x": (int(stones[2][0]) + int(stones[2][1])) / 2, "z": 0, "height": 0, "surface_id": "hop-a"}
	ok = true
	for tick in range(120):
		ok = _step(sim, level, {"move_x": 1.0}) and ok
		if int(sim._players.p0.x) >= int(stones[1][0]) and not sim._players.p0.has("hop"): break
	_check(ok and HopPath.on_stone(rows[0], int(sim._players.p0.x)) and int(sim._players.p0.x) >= int(stones[1][0]), "A pip hops onto the stone beside its friend's")
	# Stepping stones are a both-hands crossing: a carrier that steps onto the first stone drops the item and the turn ends.
	sim = _sim(level)
	for tick in range(10):
		if int(sim._players.p0.x) >= -156: break
		sim.step({"move_x": 1.0})
	sim.step({})
	sim.step({"interact": true})
	var carried := str(sim.snapshot().players.p0.get("carrying", ""))
	var shown := {}
	for tick in range(60):
		shown = sim.step({"move_x": 1.0})
		if sim.finished: break
	_check(carried == "pipsport" and sim.finished and str(shown.get("drowned", {}).get("dropped", "")) == "pipsport" and str(sim._players.p0.surface_id) == "hop-a", "A pip carrying the pipsport drops it stepping onto the first stone (both hands) and the turn ends: %s" % shown.get("drowned", {}))
	# A friend's replayed carrier drops it the same way: p1 hops the same bank onto the stone.
	sim = _sim(level)
	sim._players.p1 = sim._players.p0.duplicate()
	sim._mechanisms.items["pipsport"].holder = "p1"
	var frame: Dictionary = sim.quantize_input({"move_x": 1.0})
	for tick in range(200):
		if str(sim._players.p1.surface_id) == "hop-a": break
		sim._move(frame, "p1")
	sim.step({})
	_check(sim.finished and str(sim._drowned.get("dropped", "")) == "pipsport" and str(sim._drowned.get("slot", "")) == "p1", "A friend's replayed carrier drops the pipsport on the first stone too: %s" % sim._drowned)
	_check(CarriedItems.hands_routes(level).has("hop-a") and HandsSigns.feet(level.bridges[0]).size() == 2 and _signs_match(level), "A hop row takes both hands and shows its two hands sign, one at each foot, and the signs are exactly the both-hands set")

## The hands signs built for `level` name exactly the crossings CarriedItems.hands_routes names.
func _signs_match(level: Dictionary) -> bool:
	var signs := HandsSigns.new()
	var parent := Node3D.new()
	signs.build(level, parent)
	var shown := {}
	for entry: Dictionary in signs.signs: shown[entry.route] = true
	var hands := CarriedItems.hands_routes(level)
	var same := shown.size() == hands.size() and hands.keys().all(func(id: Variant) -> bool: return shown.has(id))
	parent.free()
	return same

## Input that flickers every tick, in every rhythm, never leaves a pip off a stone.
func _flicker() -> void:
	var level := _level()
	for rhythm: int in [1, 2, 3, 5, 7]:
		var sim := _sim(level)
		var ok := true
		for tick in range(240):
			var held := (tick / rhythm) % 2 == 0
			ok = _step(sim, level, {"move_x": 1.0} if held else {}) and ok
		_check(ok, "A pip with input held and released every %d ticks only rests on stones and banks" % rhythm)
	var sim := _sim(level)
	var ok := true
	for tick in range(300):
		ok = _step(sim, level, {"move_x": 1.0 if (tick / 11) % 2 == 0 else -1.0, "move_z": 0.4}) and ok
	_check(ok, "Turning around again and again never rests between stones")

## The crossing shuts under a hop: no stone to land on, the pip falls.
func _fall() -> void:
	var level := _level()
	var sim := _sim(level)
	var row: Dictionary = HopPath.rows_for(level, "hop-witness")[1]
	var gap_at: int = (int(row.stones[0][1]) + int(row.stones[1][0])) / 2
	sim._players.p0 = {"x": gap_at, "z": 0, "height": 0, "surface_id": "hop-b", "hop": [1, 0, HopPath.SQUAT_TICKS, gap_at, int(row.stones[1][0]) + HopPath.LAND_IN_CM]}
	sim.step({})
	sim.step({})
	_check(sim.finished, "A hop with no stone to land on (its crossing shut) falls like any pip that loses its floor")
	# Hopping at a stone that is gone from the far end of a crossing springs back to the last stone: no fall.
	sim = _sim(level)
	sim._players.p0 = {"x": 500, "z": 0, "height": 0, "surface_id": "middle"}
	for tick in range(30): sim.step({"move_x": 1.0})
	_check(not sim.finished and str(sim._players.p0.surface_id) == "middle" and not sim._players.p0.has("hop"), "A pip at a shut crossing stays on its bank")

## The leap after the falls' last stones is a plain both-hands crossing ("hands"): a carrier that steps on drops the
## item and the turn ends (the shared dropped card), an empty-handed pip crosses.
func _leap() -> void:
	for carrying: bool in [true, false]:
		var level := _level()
		# The first crossing is plain here so the carrier reaches the leap (stepping stones drop a carrier too).
		if carrying: level.bridges[0].erase("hop")
		level.bridges = [level.bridges[0], {"id": "leap", "rect_cm": [700, -60, 840, 60], "height_cm": 0, "from_surface": "middle", "to_surface": "east", "hands": true}]
		level.islands[2].rect_cm = [840, -60, 1040, 60]
		level.stages[0].gates = [{"route_id": "hop-a"}, {"route_id": "leap"}]
		level.stages[0].pressure_pads = []
		_check(CarriedItems.hands_routes(level).has("leap") and _signs_match(level), "The leap takes both hands and shows its sign")
		var sim := _sim(level)
		for tick in range(10):
			if int(sim._players.p0.x) >= -156: break
			sim.step({"move_x": 1.0})
		sim.step({})
		if carrying: sim.step({"interact": true})
		var held := str(sim.snapshot().players.p0.get("carrying", "")) == "pipsport"
		var shown := {}
		for tick in range(400):
			shown = sim.step({"move_x": 1.0})
			if sim.finished or str(sim._players.p0.surface_id) == "east": break
		if carrying: _check(held and sim.finished and str(shown.drowned.get("dropped", "")) == "pipsport" and str(sim._players.p0.surface_id) == "leap", "A pip carrying the pipsport drops it stepping onto the leap (both hands) and the turn ends: %s" % shown.get("drowned", {}))
		else: _check(not sim.finished and str(sim._players.p0.surface_id) == "east", "An empty-handed pip hops the stones and crosses the leap")

## A level without a hop row keeps its states as they were.
func _plain() -> void:
	var level := _level()
	for bridge: Dictionary in level.bridges: bridge.erase("hop")
	var sim := _sim(level)
	for tick in range(40): sim.step({"move_x": 1.0})
	_check(HopPath.rows_for(level, "plain").is_empty() and not sim._players.p0.has("hop") and sim._hop_rows().is_empty(), "A level with no hop rows has none and no pip carries a hop")

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
