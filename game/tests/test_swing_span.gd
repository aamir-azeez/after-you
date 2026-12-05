extends SceneTree
## The swing span (core/physical/pieces_rules.gd, the "swing_span" block in
## core/blocks/stage_blocks.gd), the one shared test of the piece, on a small
## witness level never registered:
##
##   yard (0 cm) with the span's post at its south east corner; the deck lies
##   east to the east isle or, a quarter turn on, south to the south isle
##
## - the turn's numbers: which quarter maps one stop on another, the rect and
##   point it turns, the ticks at SWING_DEGREES_A_SECOND, and the way a half
##   turn goes (round the side clear of floors);
## - the block expands to plain data with no problems, its tiller a selector
##   on the post, solid even on a floor too narrow for other controls; a stop
##   that is no turn of the first is a problem; with no tiller the span rests
##   at its first stop, open, and every other stop stays shut;
## - played: the tiller turns the span at once (the way is open exactly while
##   the span lies across it), a pip standing on it rides round the post to
##   the turned spot, nobody steps on until it has turned all the way, then
##   the pip on the yard walks on; an item resting on it turns with it.
const Simulation = preload("res://core/journey/simulation.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const Solid = preload("res://core/solid_footprint.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
const PIVOT := [352, 352]
const EAST := [400, 304, 592, 400]
const SOUTH := [304, 400, 400, 592]
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	MemoryTrace.enabled = false
	_numbers()
	_blocks()
	_played()
	print("SWING SPAN: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _numbers() -> void:
	_check(PiecesRules.quarters(PIVOT, EAST, SOUTH) == 1 and PiecesRules.quarters(PIVOT, SOUTH, EAST) == 3 and PiecesRules.quarters(PIVOT, EAST, EAST) == 0, "A quarter turn maps east on south and three back")
	_check(PiecesRules.quarters(PIVOT, EAST, [400, 304, 592, 401]) == -1, "No turn maps a rect on one of another size")
	var west := PiecesRules.turned_rect(EAST, PIVOT, 2)
	_check(west == [112, 304, 304, 400] and PiecesRules.quarters(PIVOT, EAST, west) == 2, "A half turn lies the deck the other way: %s" % [west])
	_check(PiecesRules.turned_point(Vector2i(500, 352), PIVOT, 1) == Vector2i(352, 500), "A spot on the deck turns with it")
	_check(PiecesRules.swing_ticks(1) == 30 and PiecesRules.swing_ticks(3) == 30 and PiecesRules.swing_ticks(2) == 60 and PiecesRules.swing_ticks(0) == 0, "It turns 90 degrees a second, the shorter way round")
	_check(PiecesRules.swing_way(PIVOT, EAST, SOUTH, []) == 1 and PiecesRules.swing_way(PIVOT, SOUTH, EAST, []) == -1, "A quarter turn goes the short way")
	_check(PiecesRules.swing_way(PIVOT, EAST, west, []) == 2 and PiecesRules.swing_way(PIVOT, EAST, west, [[300, 420, 360, 480]]) == -2 and PiecesRules.swing_way(PIVOT, EAST, west, [[300, 220, 360, 280]]) == 2, "A half turn swings round the side clear of floors")

func _blocks() -> void:
	var written := source(true)
	_check(StageBlocks.problems(written).is_empty(), "The span's block has no problems: %s" % [StageBlocks.problems(written)])
	var level := _level()
	var stage: Dictionary = level.stages[0]
	var tiller: Dictionary = stage.controls[0]
	_check(stage.platforms == [{"id": "span", "stops": ["east", "south"], "pivot_cm": PIVOT, "tiller": "swing"}], "It expands to a platform on its post: %s" % [stage.platforms])
	_check(tiller.position_cm == PIVOT and tiller.kind == "selector" and tiller["values"] == ["east", "south"] and tiller.initial == "east", "Its tiller is a selector on the post, starting at the first stop")
	_check(not Solid.of(tiller).is_empty(), "The post is solid")
	_check(PiecesRules.problems(level).is_empty(), "The span's stops are turns of one another: %s" % [PiecesRules.problems(level)])
	var narrow := level.duplicate(true)
	narrow.islands[0].rect_cm = [256, 0, 448, 400]
	Solid.with_hands(narrow)
	_check(not Solid.of(narrow.stages[0].controls[0]).is_empty(), "The post stays solid on a floor too narrow for other controls")
	var skewed := level.duplicate(true)
	skewed.bridges[1].rect_cm = [304, 400, 400, 560]
	_check(PiecesRules.problems(skewed).any(func(found: String) -> bool: return "not its first stop turned" in found), "A stop that is no turn of the first is a problem")
	var resting := StageBlocks.expand(source(false))
	var gates: Dictionary = {}
	for gate: Dictionary in resting.stages[0].gates: gates[gate.route_id] = gate.get("when", {})
	_check(resting.stages[0].get("controls", []).is_empty() and gates == {"east": {}, "south": {"any": []}}, "With no tiller it rests at its first stop, open: %s" % [gates])
	var sim := _sim(resting, {"p0": _at(200, 200, "yard")})
	sim.step({})
	_check(bool(sim._routes.east) and not bool(sim._routes.south), "A resting span stays open where it lies")

func _played() -> void:
	var level := _level()
	level.items = [{"id": "cup", "at": "deck-end"}]
	level.item_spots = [{"id": "deck-end", "surface_id": "east", "position_cm": [560, 380], "height_cm": 0}]
	var sim := _sim(level, {"p0": _at(316, 316, "yard"), "p1": _at(500, 352, "east")})
	sim.step({})
	_check(bool(sim._routes.east) and not bool(sim._routes.south), "At the start the span lies east, and only that way is open")
	sim.step({"interact": true})
	_check(sim._mechanisms.controls.swing == "south" and bool(sim._routes.south) and not bool(sim._routes.east), "The tiller turns the span south at once")
	var rider: Dictionary = sim._players.p1
	_check(rider.surface_id == "south" and int(rider.x) == 352 and int(rider.z) == 500 and "rode:span" in sim._events, "The pip on it rides round the post: %s" % [rider])
	var item: Dictionary = sim._mechanisms.items.get("cup", {})
	_check(str(item.get("surface_id", "")) == "south" and int(item.get("x", 0)) == 324 and int(item.get("z", 0)) == 560, "The item on it turns with it: %s" % [item])
	for tick in range(16): sim.step({"move_x": 0.0, "move_z": 1.0})
	_check(sim._players.p0.surface_id == "yard", "Nobody steps on while it turns: %s" % [sim._players.p0])
	for tick in range(30): sim.step({})
	for tick in range(16): sim.step({"move_x": 0.0, "move_z": 1.0})
	_check(sim._players.p0.surface_id == "south", "Once it has turned all the way the pip walks on: %s" % [sim._players.p0])

## The witness: the yard, the span, its two isles; `tiller` gives it one
## (tests/test_stage_blocks.gd proves the block with it).
static func source(tiller: bool = true) -> Dictionary:
	var span := {"block": "swing_span", "id": "span", "pivot": PIVOT, "stops": {"east": "east", "south": "south"}}
	if tiller: span["tiller"] = {"id": "swing", "surface": "yard", "owner": "p0"}
	return {"schema_version": 7, "simulation_version": 20, "id": "swing-span-witness", "version": 1, "premium": false,
		"turn_limits": {"a_ticks": 1200, "b_ticks": 1200},
		"starts": {"p0": {"position_cm": [200, 200], "height_cm": 0, "surface_id": "yard"}, "p1": {"position_cm": [100, 100], "height_cm": 0, "surface_id": "yard"}},
		"props": [],
		"islands": [{"id": "yard", "rect_cm": [0, 0, 400, 400], "height_cm": 0}, {"id": "east-isle", "rect_cm": [592, 200, 800, 400], "height_cm": 0},
			{"id": "south-isle", "rect_cm": [200, 592, 400, 800], "height_cm": 0}],
		"bridges": [{"id": "east", "rect_cm": EAST, "from_surface": "yard", "to_surface": "east-isle", "height_cm": 0},
			{"id": "south", "rect_cm": SOUTH, "from_surface": "yard", "to_surface": "south-isle", "height_cm": 0}],
		"stairs": [],
		"stages": [{"id": "turn", "version": 1, "first_player_slot": "p0", "kind": "route_endpoint", "controls": [], "levers": [], "pressure_pads": [], "ball_pads": [],
			"gates": [], "source_policy": {"kind": "route_endpoint", "when": {}}, "goal_policy": {"kind": "ring", "when": {}},
			"goal": {"id": "lamp", "position_cm": [700, 300], "surface_id": "east-isle", "height_cm": 0, "radius_cm": 40},
			"receiver_route_cm": [[700, 300]], "receiver_action_ticks": 2, "blocks": [span]}]}

static func _level() -> Dictionary:
	return PiecesRules.pin(StageBlocks.expand(source(true)), {"turn": 4})

static func _sim(level: Dictionary, players: Dictionary) -> Simulation:
	var checkpoint := Catalog.initial_checkpoint(level)
	checkpoint.next_stage_id = "turn"
	for slot: String in players: checkpoint.players[slot] = players[slot]
	var sim := Simulation.new()
	sim.simulation_version = 20
	sim._reset_trusted(level, "turn", checkpoint, {}, "a", [])
	return sim

static func _at(x: int, z: int, surface: String) -> Dictionary:
	return {"x": x, "z": z, "surface_id": surface, "height": 0}

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
		print("FAIL: " + label)
