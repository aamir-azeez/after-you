extends SceneTree
## Open controls (core/physical/open_controls.gd): the rules numbers, the
## versions pinned to them, and the rules themselves, played with real inputs
## where a real run can reach the spot:
## - 12 and 13 are their own rules (18 and 19 add open turns, which Long Way
##   Home, Turn of the Tide and the Conservatory pin);
## - a pad holds for either pip, and either pip works a lever or selector;
## - in the second turn of open turns the friend's replay presses a control on
##   the tick it pressed it, in the one world, turning it on from whatever the
##   live pip left; on a tick both press, p0's lands first and p1's turns it on
##   from there;
## - a live turn on a control the replay used replays exactly.
## (A live toggle that drowns the friend's replay: test_open_turns_memories.gd.)
## The open levels' turns are recorded again from the fixtures' inputs on
## today's rules (_first).
const Registry = preload("res://services/chapter_registry.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const Cooperative = preload("res://core/cooperative/simulation.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const Seven = preload("res://core/journey/seven_mechanisms.gd")
const HOME := "long-way-home@3"
const TIDE := "turn-of-the-tide@3"
const PATH := "the-path-you-leave"
## The memory's one press in Long Way Home's first stage: the first tiller its recording turns.
## Worked out from the recording (_find_memory_press), so a moved control needs no edit here.
var MEMORY_TURN_TICK := 0
var MEMORY_CONTROL := ""
var MEMORY_FROM := ""
var MEMORY_TO := ""
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_find_memory_press()
	_numbers()
	_pads()
	_live_turns_a_memory_control()
	_memory_toggle_ticks()
	_same_tick()
	_levers()
	print("OPEN CONTROLS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _numbers() -> void:
	_check(OpenControls.OPEN_RULES == [12, 13, 18, 19, 20, 21, 23, 24, 25, 26] and OpenControls.TIDE_RULES == [10, 13, 19, 20, 24, 25] and OpenControls.OPEN_TURNS_RULES == [18, 19, 20, 21, 23, 24, 25, 26] and 11 not in OpenControls.OPEN_RULES, "Open controls are 12 and 13, 18 and 19 with open turns, 20 with the new pieces too, 21 with the shared ball, 23 to 26 the same with pips that bonk; 11 stays the Lighthouse room's")
	_check(OpenControls.rules_for(9) == 12 and OpenControls.rules_for(7) == 12 and OpenControls.rules_for(10) == 13 and OpenControls.rules_for(19) == 19, "The open rules keep the earlier rules: tide (10) becomes 13, the rest 12, and open turns stay")
	_check(Registry.supported_rules(HOME) == [20, 25] and Registry.supported_rules(TIDE) == [19, 24] and Registry.supported_rules("conservatory@2") == [18, 23], "Each new version plays only its open rules, with open turns")
	_check(Simulation._record_version({"simulation_version": 18.0}) == 18 and Simulation._record_version({"simulation_version": 19}) == 19, "A record names its open turns rules, JSON floats included")
	_check(not Simulation.rules_allowed(Registry.definition(HOME), 9) and not Simulation.rules_allowed(Registry.definition(TIDE), 12), "No open chapter plays the old rules")
	_check(Simulation._record_version({"simulation_version": 12.0}) == 12 and Simulation._record_version({"simulation_version": 13}) == 13 and Cooperative._record_version({"simulation_version": 12.0}) == 12, "A record names its open rules, JSON floats included")
	for key: String in [HOME, TIDE, "conservatory@2"]:
		var owned := 0
		for stage: Dictionary in Registry.definition(key).stages:
			for kind: String in OpenControls.KINDS:
				for item: Dictionary in stage.get(kind, []): owned += 1 if item.has("owner_slot") else 0
		_check(owned == 0, "%s: no control names an owner" % key)

## Seven: a pad with no owner holds for either pip under open controls.
func _pads() -> void:
	var pad := {"id": "seat", "position_cm": [0, 0], "surface_id": "floor", "height_cm": 0, "radius_cm": 30}
	var on := {"x": 0, "z": 0, "height": 0, "surface_id": "floor"}
	var off := {"x": 400, "z": 0, "height": 0, "surface_id": "floor"}
	_check(Seven.held({"p0": on, "p1": off}, pad, true) and Seven.held({"p0": off, "p1": on}, pad, true) and not Seven.held({"p0": off, "p1": off}, pad, true), "An open pad holds for either pip, and for no one off it")
	var owned := pad.duplicate()
	owned["owner_slot"] = "p1"
	_check(not Seven.held({"p0": on, "p1": off}, owned, false) and Seven.held({"p0": off, "p1": on}, owned, false), "Owner rules: only the owner holds its pad")
	var stage := {"pressure_pads": [pad], "source_policy": {"branches": [{"id": "near", "pad_id": "seat"}]}}
	_check(Seven.choice(stage, {"p0": off, "p1": on}, true).get("id") == "near" and Seven.predicate({"pad_id": "seat"}, stage, {"p0": on, "p1": off}, {}, {}, true), "Choices and gates read the open pad the same way")

## The second pip walks to the replay's control and turns it back; the turn
## replays exactly, and the replay never takes it back.
func _live_turns_a_memory_control() -> void:
	var b := _receiver()
	if b == null: return
	for tick in range(MEMORY_TURN_TICK + 1): b.step({})
	_check(str(b._mechanisms.controls[MEMORY_CONTROL]) == MEMORY_TO, "The replay turned %s to %s" % [MEMORY_CONTROL, MEMORY_TO])
	var control := _entity(b.stage.controls, MEMORY_CONTROL)
	b._players.p1 = {"x": int(control.position_cm[0]), "z": int(control.position_cm[1]), "height": int(control.height_cm), "surface_id": str(control.surface_id)}
	b.step({})
	var action: Dictionary = b.context_action()
	_check(action.id == "selector" and action.target_id == MEMORY_CONTROL and action.enabled, "The second pip may turn the replay's %s (%s)" % [MEMORY_CONTROL, str(action)])
	b.step({})
	b.step({"interact": true})
	var turned_at := int(b.tick)
	for tick in range(60): b.step({})
	_check(str(b._mechanisms.controls[MEMORY_CONTROL]) == MEMORY_FROM, "The live turn holds: the replay does not take it back (turned at tick %d)" % turned_at)
	# Open turns: the first turn's part is not asked again at the end.
	_check(b._source_holds(), "On open turns undoing the replay's part does not by itself block the finish")

## A live value stays until the replay presses; its press turns the control
## on from the live value, in the one world. Owner rules copy it every tick.
func _memory_toggle_ticks() -> void:
	var b := _receiver()
	if b == null: return
	# As if the live pip had turned it to the replay's end value already.
	b._mechanisms.controls[MEMORY_CONTROL] = MEMORY_TO
	for tick in range(MEMORY_TURN_TICK): b.step({})
	_check(str(b._mechanisms.controls[MEMORY_CONTROL]) == MEMORY_TO, "Before the replay's press the live value stays")
	b.step({})
	_check(b._events.has("selector:%s" % MEMORY_CONTROL), "The replay's press lands (tick %d)" % MEMORY_TURN_TICK)
	for tick in range(30): b.step({})
	_check(str(b._mechanisms.controls[MEMORY_CONTROL]) != "", "After it, the value stays")

## On the tick the replay (p0) turns its control, the live pip (p1) presses
## it too: p0 first, then p1.
func _same_tick() -> void:
	var b := _receiver()
	if b == null: return
	for tick in range(MEMORY_TURN_TICK - 1): b.step({})
	var control := _entity(b.stage.controls, MEMORY_CONTROL)
	b._players.p1 = {"x": int(control.position_cm[0]), "z": int(control.position_cm[1]), "height": int(control.height_cm), "surface_id": str(control.surface_id)}
	b.step({})
	_check(str(b._mechanisms.controls[MEMORY_CONTROL]) == MEMORY_FROM, "The tick before, nothing has turned")
	b.step({"interact": true})
	_check(b._events.count("selector:%s" % MEMORY_CONTROL) == 2, "Both on one tick: p0's press lands, then p1's")

## Levers follow the same rule as selectors (runtime.gd): in Set the Tide the
## replay pulls a lever; a live value held opposite stays until that tick, and
## the replay's pull turns it from there; the live pip may pull it too.
func _levers() -> void:
	var level := Registry.definition(TIDE)
	var first := _first(TIDE, "set-the-tide", "turn-of-the-tide-v3-set-the-tide-a.json")
	var idle := Simulation.new()
	idle.reset(level, "set-the-tide", Registry.initial_checkpoint(TIDE), first, "b")
	var pulled_at := -1
	var lever_id := ""
	var before: Dictionary = idle._mechanisms.levers.duplicate()
	while not idle.finished and int(idle.tick) < int(first.duration_ticks):
		idle.step({})
		if idle._events.has("lever"):
			pulled_at = int(idle.tick) - 1
			for id: String in idle._mechanisms.levers:
				if bool(idle._mechanisms.levers[id]) != bool(before.get(id, false)): lever_id = id
			break
		before = idle._mechanisms.levers.duplicate()
	_check(pulled_at >= 0 and not lever_id.is_empty(), "The replay pulls a lever in Set the Tide")
	if pulled_at < 0 or lever_id.is_empty(): return
	var pulled: bool = bool(idle._mechanisms.levers[lever_id])
	var b := Simulation.new()
	b.reset(level, "set-the-tide", Registry.initial_checkpoint(TIDE), first, "b")
	b._mechanisms.levers[lever_id] = pulled
	for tick in range(pulled_at): b.step({})
	_check(bool(b._mechanisms.levers[lever_id]) == pulled, "Before the replay's pull the live lever stays (%s)" % lever_id)
	b.step({})
	_check(bool(b._mechanisms.levers[lever_id]) == (not pulled), "The replay's pull turns it from the live value (tick %d)" % pulled_at)
	var lever := _entity(b.stage.levers, lever_id)
	b._players.p1 = {"x": int(lever.position_cm[0]), "z": int(lever.position_cm[1]), "height": int(lever.get("height_cm", b._players.p1.height)), "surface_id": str(lever.surface_id)}
	var action: Dictionary = b.context_action()
	_check(action.id == "lever" and action.target_id == lever_id, "The live pip may pull the replay's lever (%s)" % str(action))

func _receiver() -> Simulation:
	var level := Registry.definition(HOME)
	var b := Simulation.new()
	var first := _first(HOME, PATH, "long-way-home-v3-%s-a.json" % PATH)
	var ok := b.reset(level, PATH, Registry.initial_checkpoint(HOME), first, "b")
	_check(ok, "%s: the second turn starts (%s)" % [HOME, b.error])
	return b if ok else null

## The tick the first turn's recording first turns a control (the replay's one press), and that control's values.
func _find_memory_press() -> void:
	var b := _receiver()
	if b == null: return
	var before: Dictionary = b._mechanisms.controls.duplicate()
	for tick in range(2000):
		b.step({})
		for id: String in b._mechanisms.controls:
			if str(b._mechanisms.controls[id]) != str(before[id]):
				MEMORY_TURN_TICK = tick
				MEMORY_CONTROL = id
				MEMORY_FROM = str(before[id])
				MEMORY_TO = str(b._mechanisms.controls[id])
				return
	_check(false, "The first turn's recording turns a control")

## Walks the live pip to `to` (cm), one axis after the other.
static func _walk(sim: Simulation, to: Array) -> void:
	for axis in range(2):
		var key := "x" if axis == 0 else "z"
		for tick in range(300):
			var gap := int(to[axis]) - int(sim._players[sim.active_slot][key])
			if absi(gap) <= 1 or sim.finished: break
			var input := {"move_x": 0.0, "move_z": 0.0}
			input["move_" + key] = clampf(float(gap) / 8.0, -1.0, 1.0)
			sim.step(input)

## An open level's first turn recorded again from fixture `name`'s inputs on
## today's rules, once per run.
var _firsts: Dictionary = {}
func _first(key: String, stage_id: String, name: String) -> Dictionary:
	if not _firsts.has(name):
		var one := Simulation.new()
		one.reset(Registry.definition(key), stage_id, Registry.initial_checkpoint(key), {}, "a")
		for frame: Dictionary in Simulation.expand_recording_inputs(_fixture(name)): one.step(frame)
		_firsts[name] = _json(one.export_recording())
	return _firsts[name]

func _fixture(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/" + name))

static func _json(value: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(value))

static func _input(frame: Dictionary) -> Dictionary:
	return frame

static func _entity(items: Array, id: String) -> Dictionary:
	for item: Dictionary in items:
		if str(item.id) == id: return item
	return {}

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
		print("FAIL: " + label)
