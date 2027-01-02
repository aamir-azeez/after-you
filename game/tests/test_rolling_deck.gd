extends SceneTree
## A deck on a cart that is pulled from place to place (core/physical/pieces_rules.gd "moves", core/blocks/stage_blocks.gd
## rolling_deck), on a stage of this suite's own: one track with a dry gap, a held one and a wet one.
## - a press goes to the one value its moves name from here, forward or back, only while that move's when holds and the
##   deck stands still; a press that does nothing changes nothing and says why;
## - a pull waits while the friend's replay steps onto the deck, live and when the turn is replayed;
## - a once lever is worked once and has no button after;
## - a deck on its way, or at a place with no floor beside it, rides its pip away;
## - every pull on the cart shows the one value;
## - a press hashes and replays the same;
## - a throw onto the deck goes only while the deck stands there, and comes down on it wherever it is by then: caught by
##   its rider, or left lying on it and carried along.
const Simulation = preload("res://core/journey/simulation.gd")
const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")
const STAGE := "roll"
var checks := 0
var failures := 0
var level: Dictionary

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	MemoryTrace.enabled = false
	level = _definition()
	_data()
	_presses()
	_replays()
	_refusals()
	_boarding()
	_forecasts()
	_once()
	_riding()
	_throws()
	print("ROLLING DECK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## One long floor under a track of four places; pulls back and on at x 300 and 400, a switch for the water, a lever for
## the wedge, and a throw from the floor onto the deck at the first place.
static func _definition() -> Dictionary:
	var made := StageBlocks.rolling_deck({"id": "cart", "places": [200, 800, 1400, 2000], "z": 0, "size": [140, 150], "up": [160, 200], "down": [300, 0], "start": "up-0",
		"held": {1: {"lever_id": "wedge"}}, "wet": {2: {"control_id": "water", "value": "IN"}}, "from": "floor", "to": "floor", "pace": 400,
		"pulls": [{"id": "back", "at": [300, -300], "surface": "floor", "way": -1}, {"id": "on", "at": [400, -300], "surface": "floor", "way": 1}]})
	var goal := [2600, -300]
	return PiecesRules.pin(StageBlocks.expand({"schema_version": 7, "simulation_version": 9, "id": "rolling-deck", "version": 1, "premium": false, "closing_ticks": 30,
		"turn_limits": {"a_ticks": 2730, "b_ticks": 2730}, "props": [], "drops": [], "stairs": [], "bridges": made.bridges,
		"starts": {"p0": {"position_cm": [400, -230], "height_cm": 0, "surface_id": "floor"}, "p1": {"position_cm": [700, -230], "height_cm": 0, "surface_id": "floor"}},
		"items": [{"id": "parcel", "at": "rest"}],
		"item_spots": [{"id": "rest", "surface_id": "floor", "position_cm": [360, -130], "height_cm": 0}, {"id": "on-deck", "surface_id": "cart-up-0", "position_cm": [360, 0], "height_cm": 200}],
		"islands": [{"id": "floor", "rect_cm": [0, -400, 2800, -75], "height_cm": 0}],
		"stages": [{"id": STAGE, "version": 1, "first_player_slot": "p0", "kind": "route_endpoint", "controls": [], "levers": [], "pressure_pads": [], "ball_pads": [], "gates": [],
			"entry_latch_routes": [], "source_policy": {"kind": "route_endpoint", "when": {}}, "receiver_route_cm": [goal], "receiver_action_ticks": 2,
			"throws": [{"id": "toss", "mark": {"surface_id": "floor", "position_cm": [360, -130], "height_cm": 0, "radius_cm": 40}, "to": "on-deck", "flight_ticks": 30, "catch_cm": 70}],
			"blocks": made.blocks + [{"block": "selector", "id": "water", "at": [1200, -300], "surface": "floor", "owner": "p0", "values": ["OUT", "IN"], "initial": "OUT"},
				{"block": "lever", "id": "wedge", "at": [1000, -300], "surface": "floor", "owner": "p0", "height": 0},
				{"block": "lever", "id": "latch", "at": [1700, -300], "surface": "floor", "owner": "p0", "height": 0, "once": true},
				{"block": "ring_bell", "id": "goal", "at": goal, "surface": "floor", "owner": "p1", "height": 0, "radius": 60, "plate": true}]}]}), {STAGE: 10})

func _data() -> void:
	_check(PiecesRules.problems(level).is_empty(), "The stage is sound: %s" % [PiecesRules.problems(level)])
	var controls: Array = level.stages[0].controls
	var on: Dictionary = controls.filter(func(control: Dictionary) -> bool: return control.id == "on")[0]
	_check(on.values.size() == 8, "The cart can stand in either pose past a wet gap: %s" % [on.values])
	_check(not on.moves.has("down-3") and on.moves["up-0"] == [{"to": "down-1"}], "An on pull goes nowhere from the last place, and one place on from the first: %s" % [on.moves])
	_check(on.moves["up-2"] == [{"to": "up-3", "when": {"control_id": "water", "value": "IN"}}, {"to": "down-3"}], "Over the wet gap the deck keeps its pose, dry it tips: %s" % [on.moves["up-2"]])
	var broken := level.duplicate(true)
	for control: Dictionary in broken.stages[0].controls:
		if control.id == "on": control.moves["up-0"] = [{"to": "nowhere"}]
	_check(not PiecesRules.problems(broken).is_empty(), "A move to a value the pull has not is a problem")

func _presses() -> void:
	var sim := _sim({"p0": [400, -260]})
	_check(_press(sim, "on") == "down-1", "On from the first place tips the deck down")
	_check(sim._mechanisms.controls.back == "down-1", "The other pull shows the same value")
	_check(not sim._context_for("p0").enabled, "A pull does nothing while the cart rolls")
	_check(_press(sim, "on") == "down-1", "A press while it rolls changes nothing")
	_rest(sim)
	_check(_press(sim, "on") == "down-1", "The wedge holds the next gap")
	sim._mechanisms.levers.wedge = true
	_check(_press(sim, "on") == "up-2", "With the wedge out it goes on and tips up")
	_rest(sim)
	sim._mechanisms.controls.water = "IN"
	_check(_press(sim, "on") == "up-3", "Over water the deck stays as it is")
	_rest(sim)
	_check(_press(sim, "on") == "up-3", "Nothing lies past the last place")
	sim._mechanisms.controls.water = "OUT"
	_check(_press(sim, "back") == "down-2", "Back over the gap run dry turns it round")
	_rest(sim)
	_check(_press(sim, "back") == "up-1", "And back again")

## The friend's turn, a walk to the pull and two presses, replays to the same tick of the same state beside an idle pip.
func _replays() -> void:
	var first := _sim({"p0": [400, -140]})
	for step in range(20): first.step({"move_z": -1.0})
	first.step({"interact": true})
	for step in range(5): first.step({})
	first.step({"interact": true})
	for step in range(200): first.step({})
	_check(first._mechanisms.controls.on == "down-1", "The turn pulled the cart once: %s" % [first._mechanisms.controls])
	var second := Simulation.new()
	second.simulation_version = OpenControls.PIECES_RULES_VERSION
	second._reset_trusted(level, STAGE, _checkpoint({"p0": [400, -140]}), first.export_recording(), "b", [])
	while second.tick < first.tick and not second.finished: second.step({})
	_check(second.error.is_empty() and second._mechanisms == first._mechanisms and second._players == first._players, "Its replay ends in the same state: %s %s" % [second.error, second._mechanisms.controls])

## Each pull that does nothing leaves the world as it is, and its button and the press both say why.
func _refusals() -> void:
	var sim := _sim({"p0": [300, -260]})
	_refused(sim, "back", "end")
	_press(sim, "on")
	_refused(sim, "on", "rolling")
	_rest(sim)
	_refused(sim, "on", "held")
	sim._mechanisms.levers.wedge = true
	sim._players.p0 = _at(400, -260, "floor", 0)
	_check(sim._context_for("p0").enabled and not sim._context_for("p0").has("why"), "A pull that goes has nothing to say")

func _refused(sim: RefCounted, id: String, why: String) -> void:
	sim._players.p0 = _at(300 if id == "back" else 400, -260, "floor", 0)
	var action: Dictionary = sim._context_for("p0")
	var before: Dictionary = sim._mechanisms.duplicate(true)
	_check(not action.enabled and action.get("why") == why, "The %s pull says %s: %s" % [id, why, action])
	sim._events.clear()
	sim._interact("p0")
	_check(sim._mechanisms == before and sim._events == ["pull_refused:p0:%s:%s" % [id, why]], "And its press changes nothing but to say so: %s" % [sim._events])

## The friend's turn pulls the cart to the second place, walks there and steps aboard. Beside it, a pull back waits from
## a little before that step until the friend stands on the deck, then takes them along. The turn replays to the same state
## beside the friend, live again, and a deck nobody is about to board never waits.
func _boarding() -> void:
	var at := {"p0": [400, -260], "p1": [300, -260]}
	var first := _sim(at)
	first.step({"interact": true})
	for step in range(88): first.step({"move_x": 1.0})
	for step in range(60): first.step({})
	var steps_on := -1
	for step in range(32):
		first.step({"move_z": 1.0})
		if steps_on < 0 and str(first._players.p0.surface_id) == "cart-down-1": steps_on = first.tick
	for step in range(300): first.step({})
	if not _check(steps_on > 0 and str(first._players.p0.surface_id) == "cart-down-1", "The friend walked aboard: %s" % [first._players.p0]): return
	var turn_one: Dictionary = first.export_recording()
	var second := _after(at, turn_one, [])
	var waited := [-1, -1]
	while second.tick < first.tick - 200 and not second.finished and second.error.is_empty():
		var why := str(second._context_for("p1").get("why", ""))
		if why == "boarding":
			if waited[0] < 0: waited[0] = second.tick
			waited[1] = second.tick
		second.step({"interact": second.tick == steps_on - 20 or second.tick == steps_on + 10})
		if second.tick == steps_on - 18: _check(second._mechanisms.controls.back == "down-1", "A pull just before the friend steps aboard waits")
	_check(waited[0] >= steps_on - Simulation.BOARDING_TICKS - 2 and waited[0] <= steps_on - 60 and absi(waited[1] - steps_on) <= 2, "It waits from about 3 s before the step until it is taken (%s, step %d)" % [waited, steps_on])
	_check(second._mechanisms.controls.back == "up-0" and not second.finished, "Once aboard the friend goes along: %s" % [second._mechanisms.controls])
	_rest(second)
	_check(str(second._players.p0.surface_id) == "cart-up-0", "The friend rode back: %s" % [second._players.p0])
	# The turn ends with the friend's replay, as a turn in play does.
	while second.tick < first.tick + 10: second.step({})
	second.pass_turn()
	var third := _after(at, second.export_recording(), [turn_one])
	while third.tick < second.tick - third.handoff_tick and not third.finished and third.error.is_empty(): third.step({})
	_check(third.error.is_empty() and third._mechanisms.controls == second._mechanisms.controls and third._players == second._players, "The turn replays to the same state: %s %s %s" % [third.error, third._mechanisms.controls, third._players])

## The look ahead goes by the whole pip: one that stops with its side over the deck counts, and one that walks against a
## deck it can't step up to never does.
func _forecasts() -> void:
	for lip: bool in [false, true]:
		var at := {"p0": [400, -260], "p1": [300, -260]}
		var first := _sim(at)
		first.step({"interact": not lip})
		for step in range(88): first.step({"move_x": 0.0 if lip else 1.0})
		for step in range(60): first.step({})
		var from: int = first.tick
		for step in range(200 if lip else 22): first.step({"move_z": 1.0})
		for step in range(60): first.step({})
		_check(str(first._players.p0.surface_id) == "floor", "The friend stayed on the floor: %s" % [first._players.p0])
		var second := _after({"p0": [400, -260], "p1": [400, -260]} if lip else at, first.export_recording(), [])
		var waited := 0
		while second.tick < first.tick - 2 and second.error.is_empty() and not second.finished:
			if second._context_for("p1").get("why", "") == "boarding": waited += 1
			second.step({})
		if lip: _check(waited == 0 and second.error.is_empty(), "A friend walking against a raised deck holds no pull back (%d ticks)" % waited)
		else: _check(waited > 30 and waited <= Simulation.BOARDING_TICKS + 22, "One about to stop half over the deck does (%d ticks)" % waited)

func _once() -> void:
	var sim := _sim({"p0": [1700, -260]})
	_check(sim._context_for("p0").id == "lever" and sim._context_for("p0").enabled, "The latch has its button")
	sim._interact("p0")
	sim.step({})
	_check(bool(sim._mechanisms.levers.latch) and not sim._context_for("p0").enabled and str(sim._context_for("p0").label).is_empty(), "Worked, it has none: %s" % [sim._context_for("p0")])
	sim._interact("p0")
	sim.step({})
	_check(bool(sim._mechanisms.levers.latch), "And a press leaves it worked")

func _riding() -> void:
	var sim := _sim({"p0": [400, -260]})
	_check(sim.snapshot().riding == false, "A pip on the floor rides nothing")
	sim._players.p0 = _at(360, 0, "cart-up-0", 200)
	_check(sim.snapshot().riding == true, "High over the low floor there is nowhere to step off")
	sim._players.p0 = _at(400, -260, "floor", 0)
	_press(sim, "on")
	sim._players.p0 = _at(360, 0, "cart-up-0", 200)
	sim._players.p0 = _at(960 + 140, 0, "cart-down-1", 0)
	_check(sim.snapshot().riding == true, "On its way the deck carries its pip off")
	_rest(sim)
	_check(sim.snapshot().riding == false, "At a place beside the floor it can step off")

func _throws() -> void:
	# Caught: the friend stands on the deck.
	var sim := _holding()
	sim._players.p1 = _at(360, 0, "cart-up-0", 200)
	_check(sim._context_for("p0").id == "throw" and sim._context_for("p0").enabled, "The deck stands there: the throw is offered")
	_throw(sim, 32)
	_check(CarriedItems.held_by(sim._mechanisms.items, "p1") == "parcel", "The rider catches it: %s" % [sim._mechanisms.items])
	# Nobody there: it lies on the deck and goes where the deck goes.
	sim = _holding()
	_throw(sim, 32)
	_check(sim._mechanisms.items.parcel.surface_id == "cart-up-0", "It comes down on the empty deck: %s" % [sim._mechanisms.items])
	sim._players.p0 = _at(400, -260, "floor", 0)
	_press(sim, "on")
	_rest(sim)
	var lying: Dictionary = sim._mechanisms.items.parcel
	_check(lying.surface_id == "cart-down-1" and int(lying.x) == 1100 and int(lying.height) == 0, "It rides the deck to its next place: %s" % [lying])
	# The deck away: no throw at all.
	sim = _holding()
	sim._mechanisms.controls.on = "down-1"
	sim._mechanisms.controls.back = "down-1"
	_rest(sim)
	sim._players.p0 = _at(360, -130, "floor", 0)
	_check(not sim._context_for("p0").enabled, "The deck is elsewhere: no throw")
	_check(str(sim._context_for("p0").get("why", "")) == "away", "The button can say why")
	sim._events.clear()
	sim._interact("p0")
	_check(CarriedItems.held_by(sim._mechanisms.items, "p0") == "parcel" and not sim.finished, "And a press keeps it in hand")
	_check(sim._events == ["throw_refused:p0:parcel:away"], "The live pip's press is told: %s" % [sim._events])
	sim._mechanisms.items.parcel = CarriedItems.held("p1")
	sim._players.p1 = _at(360, -130, "floor", 0)
	sim._events.clear()
	sim._interact("p1")
	_check(sim.active_slot == "p0" and sim._events.is_empty(), "The friend's replayed press is quiet: %s" % [sim._events])
	# The cart rolls off under it: it comes down on the deck on its way, and goes on with it.
	sim = _holding()
	_throw(sim, 5)
	sim._players.p1 = _at(400, -260, "floor", 0)
	sim._interact("p1")
	_land(sim)
	_check(not sim._decks.is_empty() and not sim.finished and sim._mechanisms.items.parcel.surface_id == "cart-down-1", "It lands on the rolling deck: %s" % [sim._mechanisms.items])
	_rest(sim)
	_check(int(sim._mechanisms.items.parcel.x) == 1100 and int(sim._mechanisms.items.parcel.height) == 0 and not sim.finished, "And is set down where the deck stops: %s" % [sim._mechanisms.items])
	# Or its rider catches it on the way.
	sim = _holding()
	sim._players.p1 = _at(360, 0, "cart-up-0", 200)
	_throw(sim, 5)
	sim._mechanisms.levers.wedge = true
	sim._mechanisms.controls.on = "down-1"
	sim._mechanisms.controls.back = "down-1"
	_land(sim)
	_check(CarriedItems.held_by(sim._mechanisms.items, "p1") == "parcel", "A rider on the rolling deck catches it: %s %s" % [sim._mechanisms.items, sim._players.p1])

func _holding() -> RefCounted:
	var sim := _sim({"p0": [360, -130]})
	sim._mechanisms.items.parcel = CarriedItems.held("p0")
	sim.step({})
	return sim

func _throw(sim: RefCounted, ticks: int) -> void:
	sim._interact("p0")
	for step in range(ticks): sim.step({})

## Until nothing is in the air, or the turn is over.
func _land(sim: RefCounted) -> void:
	while not sim._flights.is_empty() and not sim.finished and sim.error.is_empty(): sim.step({})

## Presses `id` standing at it, and the value it then shows.
func _press(sim: RefCounted, id: String) -> String:
	sim._players.p0 = _at(300 if id == "back" else 400, -260, "floor", 0)
	sim._interact("p0")
	sim.step({})
	return str(sim._mechanisms.controls[id])

func _rest(sim: RefCounted) -> void:
	sim.step({})
	var left := 400
	while not sim._decks.is_empty() and left > 0:
		sim.step({})
		left -= 1

func _sim(at: Dictionary) -> RefCounted:
	var sim := Simulation.new()
	sim.simulation_version = OpenControls.PIECES_RULES_VERSION
	sim._reset_trusted(level, STAGE, _checkpoint(at), {}, "a", [])
	return sim

## The turn after `prior`, over `earlier`, from the first turn's start.
func _after(at: Dictionary, prior: Dictionary, earlier: Array) -> RefCounted:
	var sim := Simulation.new()
	sim.simulation_version = OpenControls.PIECES_RULES_VERSION
	sim._reset_trusted(level, STAGE, _checkpoint(at), prior, "b", earlier)
	return sim

func _checkpoint(at: Dictionary) -> Dictionary:
	var start := Catalog.initial_checkpoint(level)
	for slot: String in at: start.players[slot] = _at(at[slot][0], at[slot][1], "floor", 0)
	return start

static func _at(x: int, z: int, surface: String, height: int) -> Dictionary:
	return {"x": x, "z": z, "height": height, "surface_id": surface}

func _check(ok: bool, what: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", what)
	return ok
