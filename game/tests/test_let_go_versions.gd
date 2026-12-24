extends "res://tests/test_crossings_let_go.gd"
## High and Low@3, Conservatory@3 and Long Way Home@4: the published levels with crossings
## that let go (OpenTurns.let_go), as test_crossings_let_go.gd holds for the ball levels.
## - Let go, every crossing the older version latched warns, shuts and drops a friend on it;
##   in the older version it still stays open and nothing warns.
## - A pip shut in on either side of each is freed by later turns, and so in a whole room.
## - No pip outruns a crossing it let go itself, but for one whose far bank opens it too.
## - Conservatory@3's hatch opens only with its bolt pulled and the high light up.
const HIGH := "high-and-low@3"
const CONSERVATORY := "conservatory@3"
const LONG_WAY := "long-way-home@4"
const OLDER := {HIGH: "high-and-low@2", CONSERVATORY: "conservatory@2", LONG_WAY: "long-way-home@3"}
const LIT := {"court-fork": "slash", "high-return": "slash"}
const GARDEN_LIT := {"court-fork": "slash", "high-return": "slash", "garden-return": "slash"}
const CROSSING_LIT := {"crossing-return": "slash"}
const LAMPS := {"hall-lamp": "rose", "walk-gate": "rose"}

func _run() -> void:
	var seen := {}
	for case: Dictionary in CASES:
		_shut_in(case)
		var crossing: Array = [case.key, case.route]
		if not seen.has(crossing): _let_go_from(case)
		seen[crossing] = true
	_check(seen.size() == 10, "Every crossing the older versions latched is let go (%d)" % seen.size())
	# The blue stair's own lever stands at its top and both controls at its foot, so whichever bank a pip runs to opens it again.
	_nobody_outruns([HIGH, CONSERVATORY, LONG_WAY], 24, ["blue-stair"])
	_hatch()
	for key: String in ROUTES:
		var row: Array = ROUTES[key]
		var turns: Array = []
		if row[2] > 0: turns.append_array(Witness._turn_steps(Witness.routes(key)[Registry.definition(key).stages[0].id]))
		_check(turns.size() == row[2], "%s: its first stage takes %d turns" % [key, row[2]])
		await _room(key, turns + row[1], row[0], row[2])
	for key: String in OLDER: await _warns(key, seen.keys().filter(func(crossing: Array) -> bool: return crossing[0] == key).map(func(crossing: Array) -> String: return crossing[1]))
	print("LET GO VERSIONS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## As SHUT_IN: the first pip lets go, the second cannot get out, the first opens it again,
## the second walks out.
const CASES := [
	{"name": "the loft, the shore switch let go", "key": HIGH, "stage": 0, "first": [-292, -52, "shore"], "second": [0, 0, "loft"], "levers": {"shore-lever": true}, "route": "blue-stair", "floor": "loft", "out": "shore",
		"turns": [[["walk", [-400, -52]], ["wait", 20]], [["input", 40, -100, 0, false]], [["walk", [-292, -52]]], [["walk", [-60, 10]], ["walk", [-300, 10]]]]},
	{"name": "the shore, the top lever turned off", "key": HIGH, "stage": 0, "first": [-30, -54, "loft"], "second": [-400, 0, "shore"], "levers": {"stair-top-lever": true}, "route": "blue-stair", "floor": "shore", "out": "loft",
		"turns": [[["walk", [-60, -54]], ["tap"], ["wait", 20]], [["input", 40, 100, 0, false]], [["tap"], ["wait", 5]], [["walk", [-300, 20]], ["walk", [0, 20]]]]},
	{"name": "the shore, the ledge switch let go", "key": HIGH, "stage": 1, "first": [232, 112, "lower-ledge"], "second": [-400, 112, "shore"], "route": "lower-causeway", "floor": "shore", "out": "lower-ledge",
		"turns": [[["walk", [300, 112]], ["wait", 20]], [["input", 40, 100, 0, false]], [["walk", [232, 112]]], [["walk", [160, 112]]]]},
	{"name": "the ledge, its own switch let go", "key": HIGH, "stage": 1, "first": [232, 112, "lower-ledge"], "second": [160, 112, "lower-ledge"], "route": "lower-causeway", "floor": "lower-ledge", "out": "shore",
		"turns": [[["walk", [300, 112]], ["wait", 20]], [["input", 40, -100, 0, false]], [["walk", [232, 112]]], [["walk", [-300, 112]]]]},
	{"name": "the garden, the ledge switch let go", "key": HIGH, "stage": 1, "first": [232, 112, "lower-ledge"], "second": [860, 112, "garden"], "route": "red-passage", "floor": "garden", "out": "lower-ledge",
		"turns": [[["walk", [170, 112]], ["wait", 20]], [["input", 40, -100, 0, false]], [["walk", [232, 112]]], [["walk", [300, 112]]]]},
	{"name": "the ledge, the garden lever turned off", "key": HIGH, "stage": 1, "first": [830, 56, "garden"], "second": [300, 100, "lower-ledge"], "levers": {"garden-lever": true}, "route": "red-passage", "floor": "lower-ledge", "out": "garden",
		"turns": [[["walk", [780, 56]], ["tap"], ["wait", 20]], [["input", 40, 100, 0, false]], [["tap"], ["wait", 5]], [["walk", [860, 130]]]]},
	{"name": "the gallery, the light turned off", "key": CONSERVATORY, "stage": 0, "first": [-416, -340, "fork-balcony"], "second": [80, -256, "gallery"], "controls": LIT, "route": "high-stair", "floor": "gallery", "out": "court",
		"turns": [[["tap"], ["wait", 20]], [["input", 40, -100, 0, false]], [["tap"], ["wait", 5]], [["walk", [-200, -256]]]]},
	{"name": "the court, the light turned off", "key": CONSERVATORY, "stage": 0, "first": [-416, -340, "fork-balcony"], "second": [-250, -256, "court"], "controls": LIT, "route": "high-stair", "floor": "court", "out": "gallery",
		"turns": [[["tap"], ["wait", 20]], [["input", 40, 100, 0, false]], [["tap"], ["wait", 5]], [["walk", [80, -256]]]]},
	{"name": "the garden, its light turned off", "key": CONSERVATORY, "stage": 0, "first": [384, -250, "gallery"], "second": [800, 16, "garden"], "controls": GARDEN_LIT, "route": "garden-door", "floor": "garden", "out": "lower-room",
		"turns": [[["walk", [384, -226]], ["tap"], ["wait", 20]], [["input", 40, -100, 0, false]], [["tap"], ["wait", 5]], [["walk", [450, 16]]]]},
	{"name": "the lower room, the garden light turned off", "key": CONSERVATORY, "stage": 0, "first": [384, -250, "gallery"], "second": [450, 16, "lower-room"], "controls": GARDEN_LIT, "route": "garden-door", "floor": "lower-room", "out": "garden",
		"turns": [[["walk", [384, -226]], ["tap"], ["wait", 20]], [["input", 40, 100, 0, false]], [["tap"], ["wait", 5]], [["walk", [800, 16]]]]},
	{"name": "the court, the crossing light turned off", "key": CONSERVATORY, "stage": 1, "first": [784, -64, "garden"], "second": [-300, 208, "court"], "controls": CROSSING_LIT, "route": "lower-crossing", "floor": "court", "out": "lower-room",
		"turns": [[["walk", [756, -64]], ["tap"], ["wait", 20]], [["input", 40, 100, 0, false]], [["tap"], ["wait", 5]], [["walk", [448, 208]]]]},
	{"name": "the lower room, the crossing light turned off", "key": CONSERVATORY, "stage": 1, "first": [784, -64, "garden"], "second": [448, 208, "lower-room"], "controls": CROSSING_LIT, "route": "lower-crossing", "floor": "lower-room", "out": "court",
		"turns": [[["walk", [756, -64]], ["tap"], ["wait", 20]], [["input", 40, -100, 0, false]], [["tap"], ["wait", 5]], [["walk", [-300, 208]]]]},
	{"name": "the porch, the near window let go", "key": LONG_WAY, "stage": 1, "first": [688, 176, "garden"], "second": [980, 212, "near-porch"], "route": "near-crossing", "floor": "near-porch", "out": "garden",
		"turns": [[["walk", [600, 176]], ["wait", 20]], [["input", 40, -100, 0, false]], [["walk", [688, 176]]], [["walk", [744, 212]]]]},
	{"name": "the garden, its near window let go", "key": LONG_WAY, "stage": 1, "first": [688, 176, "garden"], "second": [744, 212, "garden"], "route": "near-crossing", "floor": "garden", "out": "near-porch",
		"turns": [[["walk", [600, 176]], ["wait", 20]], [["input", 40, 100, 0, false]], [["walk", [688, 176]]], [["walk", [980, 212]]]]},
	{"name": "the home room, the porch shutter put up", "key": LONG_WAY, "stage": 1, "first": [980, 224, "near-porch"], "second": [1400, 212, "home-room"], "controls": {"porch-shutter": "down"}, "route": "porch-door", "floor": "home-room", "out": "near-porch",
		"turns": [[["tap"], ["wait", 20]], [["input", 40, -100, 0, false]], [["tap"], ["wait", 5]], [["walk", [1070, 212]]]]},
	{"name": "the porch, its shutter put up", "key": LONG_WAY, "stage": 1, "first": [980, 224, "near-porch"], "second": [1070, 212, "near-porch"], "controls": {"porch-shutter": "down"}, "route": "porch-door", "floor": "near-porch", "out": "home-room",
		"turns": [[["tap"], ["wait", 20]], [["input", 40, 100, 0, false]], [["tap"], ["wait", 5]], [["walk", [1400, 212]]]]},
	{"name": "the garden walk, the lamp put out", "key": LONG_WAY, "stage": 1, "first": [564, 262, "garden"], "second": [736, 600, "garden-walk"], "controls": {"hall-lamp": "moss"}, "route": "garden-arch", "floor": "garden-walk", "out": "garden",
		"turns": [[["tap"], ["wait", 20]], [["input", 40, 0, -100, false]], [["tap"], ["wait", 5]], [["walk", [736, 280]]]]},
	{"name": "the garden, its lamp put out", "key": LONG_WAY, "stage": 1, "first": [564, 262, "garden"], "second": [736, 280, "garden"], "controls": {"hall-lamp": "moss"}, "route": "garden-arch", "floor": "garden", "out": "garden-walk",
		"turns": [[["tap"], ["wait", 20]], [["input", 40, 0, 100, false]], [["tap"], ["wait", 5]], [["walk", [736, 600]]]]},
	{"name": "the home room, the garden gate turned", "key": LONG_WAY, "stage": 1, "first": [1236, 596, "garden-walk"], "second": [1312, 250, "home-room"], "controls": LAMPS, "route": "garden-door", "floor": "home-room", "out": "garden-walk",
		"turns": [[["tap"], ["wait", 20]], [["input", 40, 0, 100, false]], [["tap"], ["wait", 5], ["tap"], ["wait", 5]], [["walk", [1312, 580]]]]},
	{"name": "the garden walk, its gate turned", "key": LONG_WAY, "stage": 1, "first": [1236, 596, "garden-walk"], "second": [1312, 580, "garden-walk"], "controls": LAMPS, "route": "garden-door", "floor": "garden-walk", "out": "home-room",
		"turns": [[["tap"], ["wait", 20]], [["input", 40, 0, -100, false]], [["tap"], ["wait", 5], ["tap"], ["wait", 5]], [["walk", [1312, 250]]]]},
]

## `case`'s first turn with the friend standing on the crossing: here it warns, shuts and
## the friend falls; in the older version it stays open under it.
func _let_go_from(case: Dictionary) -> void:
	for key: String in [case.key, OLDER[case.key]]:
		var newer: bool = key == case.key
		var level := Registry.definition(key)
		var rect: Array = _route(level, case.route).rect_cm
		var opening := _placed(key, case.stage, {"p0": case.first, "p1": [(int(rect[0]) + int(rect[2])) / 2, (int(rect[1]) + int(rect[3])) / 2, case.route]}, [], [], case.get("levers", {}), case.get("controls", {}))
		if level.stairs.any(func(stair: Dictionary) -> bool: return stair.id == case.route):
			opening.players.p1.height = 80
			opening.checkpoint_hash = Catalog.checkpoint_hash(opening)
		var sim := _begin(key, opening)
		_hold(sim, IDLE, 3)
		sim._after_move("p1") # as its own step onto it does
		_check(bool(sim._routes[case.route]) and str(sim._players.p1.surface_id) == case.route, "%s: %s holds the friend (%s)" % [key, case.route, Witness._where(sim)])
		Witness._play(sim, case.turns[0])
		_hold(sim, IDLE, 30)
		if newer: _check(not bool(sim._routes[case.route]) and str(sim._drowned.get("slot", "")) == "p1" and sim._drowned.has("sky") and not sim.can_commit(), "%s: %s shuts and its friend falls (%s)" % [key, case.route, sim._drowned])
		else: _check(bool(sim._routes[case.route]) and sim.snapshot().route_progress.get("closing", {}).is_empty() and sim._drowned.is_empty(), "%s: %s still stays as published (%s)" % [key, case.route, sim._drowned])

## The balcony's hatch waits for its bolt and the high light, and shuts at once without either.
func _hatch() -> void:
	for row: Array in [[true, {}, false], [false, LIT, false], [true, LIT, true]]:
		var sim := _begin(CONSERVATORY, _placed(CONSERVATORY, 0, {"p0": [-484, -64, "fork-balcony"]}, [], [], {"hatch-bolt": row[0]}, row[1]))
		_hold(sim, _way(0.0, 1.0), 10)
		_check((str(sim._players.p0.surface_id) == "court") == row[2], "The hatch %s with its bolt %s and the light %s (%s)" % ["opens" if row[2] else "stays shut", "pulled" if row[0] else "home", "up" if row[1] == LIT else "out", Witness._where(sim)])
	var lit := _begin(CONSERVATORY, _placed(CONSERVATORY, 0, {"p0": [-416, -340, "fork-balcony"]}, [], [], {"hatch-bolt": true}, LIT))
	_hold(lit, IDLE, 1)
	var opened := bool(lit._routes["balcony-hatch"])
	Witness._play(lit, [["tap"]])
	_check(opened and not bool(lit._routes["balcony-hatch"]), "The hatch shuts as soon as the light goes out")

## A whole room each: [the floor the friend is shut in on, the turns, how many turns the stage before takes].
const ROUTES := {
	HIGH: ["loft", [
		[["walk", [-400, -128]], ["walk", [-400, 56]], ["walk", [-246, 56]], ["tap"], ["walk", [-400, 56]], ["walk", [-400, -100]], ["walk", [-300, -76]], ["wait", 100]],
		[["wait", 40], ["walk", [-40, 0]], ["walk", [0, 0]]],
		[["walk", [-400, -52]], ["wait", 20]],
		[["input", 40, -100, 0, false]],
		[["walk", [-292, -52]]],
	], 0],
	CONSERVATORY: ["gallery", [
		[["walk", [-416, 128]], ["tap"], ["walk", [-416, -352]], ["tap"], ["wait", 200]],
		[["wait", 100], ["walk", [-584, -256]], ["walk", [80, -256]]],
		[["tap"], ["wait", 20]],
		[["input", 40, -100, 0, false]],
		[["tap"], ["wait", 5]],
	], 0],
	LONG_WAY: ["near-porch", [
		[["walk", [704, 176]], ["wait", 200]],
		[["wait", 40], ["walk", [736, 212]], ["walk", [980, 212]]],
		[["walk", [600, 176]], ["wait", 20]],
		[["input", 40, -100, 0, false]],
		[["walk", [688, 176]]],
	], 3],
}
