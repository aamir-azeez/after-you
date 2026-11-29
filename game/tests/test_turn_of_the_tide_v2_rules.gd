extends SceneTree
## turn-of-the-tide@2 on the tide rules (core/journey/simulation.gd
## TIDE_RULES_VERSION), played with real inputs:
## - the definition pins rules 10, keeps no crossing on entry and closes in
##   `closing_ticks`; @1 still plays rules 9 with none of it;
## - every Set the Tide pair of @1 still finishes (V2.BROKEN_PAIRS lists any that do not);
## - the nine Slack Water cells play in turn_of_the_tide_v2_cells.gd (one suite per history);
## - every Slack Water start pose stands on open floor at its first tick, in
##   either turn, and from every accepted stage-one end the bell terrace has a
##   way home to the west bank under Slack Water's gates (also after a HIGH end
##   whose second spirit crossed at half without the gangway);
## - a crossing closes 45 ticks after its gate stops holding, a spirit still on
##   it drowns (the live one or the memory), one that steps off in time does
##   not, a gate that holds again inside the window never shuts, and a memory
##   walking onto a crossing already shut drowns at once;
## - the stepping stones left high by a low tide drown no one (@3 played, the
##   same rule as @2): a pip on one as it shuts stays up there with Finish
##   held, and walking off it falls where it stood, live or as the memory,
##   ending the turn as a drowning does and replaying exactly;
## - the drowned and fell lines read "you", "your friend", or solo "your memory";
## - the removed settled-source @2 is retired.
const KEY := "turn-of-the-tide@2"
const Registry = preload("res://services/chapter_registry.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const Tide = preload("res://tests/turn_of_the_tide_witness.gd")
const V2 = preload("res://tests/turn_of_the_tide_v2_witness.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SET := "set-the-tide"
const SLACK := "slack-water"
## From the beach start to the middle of the sand bar (x -128..0, z 288..416).
const ON_THE_BAR := [["w", [-320, 352]], ["w", [-60, 352]]]
## Tide @3's beach start to the first mill steps: Tide.APPROACH moved by the
## floor spread (core/journey/turn_of_the_tide_v3_catalog.gd _dx_point: the walk
## points at x 96 and 192 each move 64 cm east).
const V3_APPROACH := [["w", [-320, 352]], ["w", [160, 352]], ["w", [160, -352]], ["w", [256, -352]]]
const REMOVED_V2 := "df0c4209c74b93d547cc5cdc8ca049944f810fbce42dccc6e57e305122de390c"
var checks := 0
var failures := 0
var level: Dictionary = {}
var initial: Dictionary = {}

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	level = Registry.definition(KEY)
	initial = Registry.initial_checkpoint(KEY)
	var digest := Canonical.digest(level)
	_definition()
	var ends := _stage_one()
	_starts(ends)
	_high_without_gangway()
	_closing_and_drowning()
	_memory_drowns(ends.get("low", {}))
	_memory_steps_onto_shut(ends.get("half", {}))
	_no_finish_while_closing()
	_left_high()
	_lines()
	_check(Canonical.digest(Registry.definition(KEY)) == digest, "Playing never changes the definition")
	print("TURN OF THE TIDE V2 RULES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _definition() -> void:
	var earlier := Registry.definition("turn-of-the-tide@1")
	_check(int(level.simulation_version) == Simulation.TIDE_RULES_VERSION and Registry.supported_rules(KEY) == [10], "@2 pins the tide rules (10) and plays nothing else")
	_check(int(earlier.simulation_version) == 9 and Registry.supported_rules("turn-of-the-tide@1") == [9], "@1 still pins rules 9")
	_check(int(level.closing_ticks) == 45 and not earlier.has("closing_ticks"), "A closing crossing keeps its floor 45 ticks in @2 only")
	for stage: Dictionary in level.stages:
		_check(stage.entry_latch_routes.is_empty(), "No crossing in %s is kept on entry" % stage.id)
	_check(REMOVED_V2 != Canonical.digest(level), "The removed settled-source @2 is not this one, so its journal is moved aside")
	# @1 on rules 9: no closing state, no drowning, kept routes as published.
	var old := Simulation.new()
	old.reset(earlier, SET, Registry.initial_checkpoint("turn-of-the-tide@1"), {}, "a")
	old.step({})
	var snap: Dictionary = old.snapshot()
	_check(not snap.has("drowned") and not snap.route_progress.has("closing") and not old._state_body().has("closing"), "@1 snapshots and state carry nothing of the tide rules")

## Every @1 stage-one pair; returns the three main ends' checkpoints by history.
func _stage_one() -> Dictionary:
	var ends: Dictionary = {}
	for name: String in Tide.PAIRS:
		var spec: Array = Tide.PAIRS[name]
		var played := V2.pair(level, SET, initial, Tide.a_routes()[spec[0]], Tide.b_routes()[spec[1]])
		if V2.BROKEN_PAIRS.has(name):
			_check(not played.error.is_empty(), "%s no longer finishes: it %s (%s)" % [name, V2.BROKEN_PAIRS[name], played.error])
			continue
		_check(played.error.is_empty(), "Set the Tide %s still finishes on the tide rules: %s" % [name, played.error])
		if not played.error.is_empty(): continue
		_check(played.checkpoint.mechanisms.latched_bridges.is_empty(), "%s keeps no route for Slack Water" % name)
		_way_home(played.checkpoint, name)
		if name in ["low", "half", "high"]: ends[name] = played.checkpoint
	return ends

## From the bell terrace, the second spirit (p1, Slack Water's first player)
## reaches the west bank over routes open under Slack Water's gates on this
## end state: its own and unowned crossings, either way.
func _way_home(end: Dictionary, label: String) -> void:
	var a := Simulation.new()
	a.reset(level, SLACK, end, {}, "a")
	var reached := {"r-terrace": true}
	var grew := true
	while grew:
		grew = false
		for route: Dictionary in level.bridges + level.stairs:
			if not bool(a._routes.get(route.id, false)) or str(route.get("owner_slot", "")) not in ["", "p1"]: continue
			for pair: Array in [[route.from_surface, route.to_surface], [route.to_surface, route.from_surface]]:
				if reached.has(pair[0]) and not reached.has(pair[1]):
					reached[pair[1]] = true
					grew = true
	_check(reached.has("w-terrace") or reached.has("w-beach") or reached.has("w-quay"), "After %s the bell terrace has a way home to the west bank in Slack Water" % label)

## A HIGH end where A pulled the sluice at half on the way up, and B crossed
## the stones at half (no gangway): Slack Water is still playable.
func _high_without_gangway() -> void:
	var a_ops: Array = Tide.APPROACH + [Tide.T, ["w",[96,-352]],["w",[96,0]],["w",[704,0]],["w",[704,96]],Tide.T,["w",[704,0]],["w",[96,0]],["w",[96,-352]],["w",[192,-352]],Tide.T,
		["w",[1088,-448]],Tide.T,["w",[1088,-352]],["w",[320,-512]]]
	var played := V2.pair(level, SET, initial, a_ops, Tide.b_routes()["half"])
	_check(played.error.is_empty(), "A HIGH end with the sluice pulled at half and B over the stones finishes: " + str(played.error))
	if not played.error.is_empty(): return
	var end: Dictionary = played.checkpoint
	_check(end.mechanisms.controls.tide == "high" and not end.mechanisms.levers.get("gangway", false), "That end is high water with the gangway never pulled")
	_way_home(end, "a HIGH end without the gangway")
	var slack := V2.pair(level, SLACK, end, V2.p1_route(end, "punt"), V2.p0_way("high", "punt"))
	_check(slack.error.is_empty(), "Slack Water's punt still finishes after that end: " + str(slack.error))

## Each stage-one end's Slack Water start: both spirits stand on open floor,
## and a first tick of either turn drowns nobody.
func _starts(ends: Dictionary) -> void:
	for history: String in ends:
		var a := Simulation.new()
		_check(a.reset(level, SLACK, ends[history], {}, "a"), "Slack Water starts after %s" % history)
		for slot: String in ["p0", "p1"]:
			var surface := str(a._players[slot].surface_id)
			_check(not a._routes.has(surface) or bool(a._routes[surface]), "After %s, %s starts on open floor (%s)" % [history, slot, surface])
		a.step({})
		_check(a.snapshot().drowned.is_empty() and not a.finished, "After %s, the first tick drowns nobody" % history)
		# The second turn too, beside a recorded first one.
		var p1 := Simulation.new()
		p1.reset(level, SLACK, ends[history], {}, "a")
		Tide.play(p1, V2.p1_route(ends[history], "punt"))
		var b := Simulation.new()
		_check(p1.can_commit() and b.reset(level, SLACK, ends[history], p1.export_recording(), "b"), "After %s, the second turn starts beside its memory" % history)
		b.step({})
		_check(b.snapshot().drowned.is_empty() and not b.finished, "After %s, the second turn's first tick drowns nobody" % history)

## Stage one, the LOW memory turning the tide while the second spirit stands
## on the sand bar.
func _closing_and_drowning() -> void:
	var a := _source(Tide.a_routes()["low"])
	var first: Dictionary = a.export_recording()
	# Stays on sand-1: the memory's first turn closes it, 45 ticks later it shuts.
	var b := _receiver(first)
	Tide.play(b, ON_THE_BAR)
	var closed_at := -1
	while not b.finished:
		b.step({})
		if b._events.has("closing:sand-1") and closed_at < 0: closed_at = int(b.tick) - 1
	var drowned: Dictionary = b.snapshot().drowned
	_check(closed_at > 0 and drowned.get("slot") == "p1" and drowned.get("route") == "sand-1" and int(drowned.tick) == closed_at + 45, "Left on the sand bar, the second spirit drowns 45 ticks after it starts closing (%s, closing at %d)" % [str(drowned), closed_at])
	_check(not b.can_commit() and not b.complete and b.commit_reason() == Simulation.DROWNED_YOU and b.export_recording().outcome.keys() == ["source_ready", "objective_complete"], "A drowned turn cannot be saved, says so, and records the usual outcome")
	_check(Simulation.verify_recording(level, Tide.json(b.export_recording()), Tide.json(initial), Tide.json(first)).valid, "The drowned turn replays exactly (Retry and Preview see the same ending)")
	# Steps off as soon as it starts closing.
	var c := _receiver(first)
	Tide.play(c, ON_THE_BAR)
	while not c.finished and not c._events.has("closing:sand-1"): c.step({})
	for _tick in range(30): c.step({"move_x": -1.0})
	for _tick in range(60): c.step({})
	_check(c.snapshot().drowned.is_empty() and str(c._players.p1.surface_id) == "w-beach", "Stepping off inside the 45 ticks is safe")
	# The memory turns low -> half -> high -> low at once, then waits: the bar
	# holds again inside the window and never shuts.
	var quick: Array = Tide.a_routes()["low"].slice(0, Tide.APPROACH.size()) + [Tide.T, Tide.T, Tide.T, ["n", 90]] + Tide.a_routes()["low"].slice(Tide.APPROACH.size())
	var d := _receiver(_source(quick).export_recording())
	Tide.play(d, ON_THE_BAR)
	var first_close := -1
	while not d.finished and (first_close < 0 or int(d.tick) <= first_close + 60):
		d.step({})
		if first_close < 0 and d._events.has("closing:sand-1"): first_close = int(d.tick) - 1
	_check(first_close > 0 and d.snapshot().drowned.is_empty() and bool(d._routes["sand-1"]) and not d._closing.has("sand-1"), "A gate that holds again inside the window keeps the crossing open (closing at %d)" % first_close)

## Stage two after LOW: p0 turns the tide while its memory walks home over
## the slipway and the sand bar.
func _memory_drowns(low_end: Dictionary) -> void:
	if low_end.is_empty():
		_check(false, "Slack Water after LOW is reachable")
		return
	var a := Simulation.new()
	a.reset(level, SLACK, low_end, {}, "a")
	Tide.play(a, V2.p1_route(low_end, "sea-lock"))
	_check(a.can_commit(), "The memory's Slack Water turn commits")
	var first: Dictionary = a.export_recording()
	var b := Simulation.new()
	b.reset(level, SLACK, low_end, first, "b")
	Tide.play(b, [["w", Tide.WHEEL["low"]], Tide.T])
	while not b.finished: b.step({})
	var drowned: Dictionary = b.snapshot().drowned
	_check(drowned.get("slot") == "p1" and drowned.get("route") in ["slipway", "sand-1"] and b.commit_reason() == Simulation.DROWNED_FRIEND, "Turning the tide under the memory drowns it on its crossing (%s)" % str(drowned))

## Stage two after HALF: p0 turns the tide as soon as its memory is off the
## far stones, so the middle stones have shut before the memory reaches them;
## it drowns the tick it steps on, with no closing of its own.
func _memory_steps_onto_shut(half_end: Dictionary) -> void:
	if half_end.is_empty():
		_check(false, "Slack Water after HALF is reachable")
		return
	var a := Simulation.new()
	a.reset(level, SLACK, half_end, {}, "a")
	Tide.play(a, V2.p1_route(half_end, "punt"))
	var first: Dictionary = a.export_recording()
	var b := Simulation.new()
	b.reset(level, SLACK, half_end, first, "b")
	Tide.play(b, [["w", [Tide.STEP["half"][0], Tide.LANE]], ["d", Tide.WHEEL["half"]]])
	while not b.finished and int(b._players.p1.x) >= 1100: b.step({})
	Tide.play(b, [Tide.T])
	# The tide turned this tick: stones-2 shuts at this deadline.
	var shuts := int(b._closing.get("stones-2", -1))
	var drown_events: Array = []
	while not b.finished:
		b.step({})
		if b.finished: drown_events = b._events.duplicate()
	var drowned: Dictionary = b.snapshot().drowned
	_check(drowned.get("slot") == "p1" and drowned.get("route") == "stones-2" and shuts > 0 and int(drowned.tick) > shuts and not drown_events.has("closing:stones-2"), "A memory walking onto a crossing already shut drowns the tick it steps on (%s, shut at %d)" % [str(drowned), shuts])

## A first turn on its wheel step turns the tide and steps back on while the
## step closes: Finish is held, says why, and once the step shuts the spirit
## drowns. No saved end has a spirit on a closing crossing.
func _no_finish_while_closing() -> void:
	var a := Simulation.new()
	a.reset(level, SET, initial, {}, "a")
	Tide.play(a, Tide.a_routes()["low"])
	_check(a.can_commit(), "The LOW memory holds its wheel step and could finish")
	Tide.play(a, [["w", Tide.WHEEL["low"]], Tide.T, ["w", Tide.STEP["low"]]])
	_check(a._closing.has("wheel-step") and str(a._players.p0.surface_id) == "wheel-step" and not a.can_commit() and a.commit_reason() == Simulation.ON_CLOSING and PlayerCopy.from_canonical(Simulation.ON_CLOSING) == PlayerCopy.JOURNEY_ON_CLOSING, "Back on the closing step, Finish is held and says why (%s)" % a.commit_reason())
	while not a.finished: a.step({})
	_check(a.snapshot().drowned.get("route") == "wheel-step" and not a.can_commit(), "The step shuts under it and it drowns")

## @3 (open turns, the tide rules): the memory turns the tide to half, waits
## while the live pip walks onto the first stones, then turns it high and low.
## The stones shut left high, not under water: the pip stays up there and
## Finish is held, saying why; walking off, it falls where it stood, the turn
## ends as a drowning does and replays exactly. Then a memory the live pip's
## tide leaves high on the stones falls when its recording walks on.
func _left_high() -> void:
	var key := "turn-of-the-tide@3"
	var open_level := Registry.definition(key)
	var start := Registry.initial_checkpoint(key)
	var a := Simulation.new()
	a.reset(open_level, SET, start, {}, "a")
	var trouble := Tide.play(a, V3_APPROACH + [Tide.T, ["n", 420], Tide.T, Tide.T, ["n", 90]])
	_check(trouble.is_empty() and a._mechanisms.controls.tide == "low" and a.can_commit(), "The memory turns the tide to half, waits, then turns it high and low (%s)" % trouble)
	var first: Dictionary = a.export_recording()
	var b := Simulation.new()
	b.reset(open_level, SET, start, first, "b")
	while not b.finished and not bool(b._routes.get("stones-1", false)): b.step({})
	trouble = Tide.play(b, [["w", [-176, 416]], ["w", [-176, 0]], ["w", [0, 0]]])
	_check(trouble.is_empty() and str(b._players.p1.surface_id) == "stones-1", "The live pip walks onto the first stones at half tide (%s)" % trouble)
	var stood: Dictionary = b._players.p1.duplicate()
	while not b.finished and not b._high.has("p1"): b.step({})
	_check(b._high.has("p1") and b._mechanisms.controls.tide == "low" and b.snapshot().drowned.is_empty() and not b.can_commit() and not b._may_pass() and b.commit_reason() == Simulation.LEFT_HIGH and PlayerCopy.from_canonical(Simulation.LEFT_HIGH) == PlayerCopy.JOURNEY_LEFT_HIGH, "Shut at low tide, the stones leave the pip high, not drowned; Finish is held and says why (%s)" % b.commit_reason())
	for _tick in range(30): b.step({})
	_check(not b.finished and b._high.has("p1") and str(b._players.p1.surface_id) == "stones-1", "Standing still, it stays up there")
	b.step({"move_x": 1.0, "move_z": 0.0})
	var fell: Dictionary = b.snapshot().drowned
	_check(b.finished and fell.get("fell") == true and fell.get("slot") == "p1" and fell.get("route") == "stones-1" and int(b._players.p1.x) == int(stood.x) and b._events.has("fell:p1"), "Walking off, it falls where it stood and the turn ends (%s)" % str(fell))
	_check(not b.can_commit() and not b.keeps_draft() and b.commit_reason() == Simulation.FELL_YOU, "A fall cannot be saved and says so")
	var again := Simulation.new()
	again.reset(open_level, SET, start, first, "b")
	for input: Dictionary in Simulation.expand_recording_inputs(b.export_recording()): again.step(input)
	_check(again.finished and again.snapshot().drowned == fell and again.state_hash() == b.state_hash(), "The fall replays exactly from its recording (Retry and Preview see the same ending)")
	var memory := Simulation.new()
	memory.reset(open_level, SET, start, {}, "a")
	trouble = Tide.play(memory, V3_APPROACH + [Tide.T, ["w", [160, -352]], ["w", [160, 0]], ["w", [0, 0]], ["n", 120], ["w", [-250, 0]]])
	_check(trouble.is_empty() and memory.can_commit(), "The memory turns the tide to half and crosses the first stones, resting on them (%s)" % trouble)
	var c := Simulation.new()
	c.reset(open_level, SET, start, memory.export_recording(), "b")
	while not c.finished and not (str(c._players.p0.surface_id) == "stones-1" and int(c._players.p0.x) <= 1): c.step({})
	# The live pip's tide falls under the memory (its own wheel turn, as a control the memory never touches again).
	c._mechanisms.controls["tide"] = "low"
	var rested: Dictionary = {}
	while not c.finished:
		c.step({})
		if rested.is_empty() and c._high.has("p0") and c.commit_reason() == Simulation.LEFT_HIGH: rested = c._players.p0.duplicate()
	var memory_fell: Dictionary = c.snapshot().drowned
	_check(not rested.is_empty() and memory_fell.get("fell") == true and memory_fell.get("slot") == "p0" and int(c._players.p0.x) == int(rested.x) and c.commit_reason() == Simulation.FELL_FRIEND, "A memory left high falls where it stood when its recording walks on (%s)" % str(memory_fell))

func _lines() -> void:
	_check(PlayerCopy.from_canonical(Simulation.DROWNED_YOU) == PlayerCopy.JOURNEY_DROWNED_YOU and PlayerCopy.from_canonical(Simulation.DROWNED_YOU, true) == PlayerCopy.JOURNEY_DROWNED_YOU, "The player's own drowning reads the same online and solo")
	_check(PlayerCopy.from_canonical(Simulation.DROWNED_FRIEND) == PlayerCopy.JOURNEY_DROWNED_FRIEND and PlayerCopy.from_canonical(Simulation.DROWNED_FRIEND, true) == PlayerCopy.JOURNEY_DROWNED_MEMORY, "The memory's drowning says your friend online and your memory solo")
	_check(PlayerCopy.from_canonical(Simulation.FELL_YOU) == PlayerCopy.JOURNEY_FELL_YOU and PlayerCopy.from_canonical(Simulation.FELL_YOU, true) == PlayerCopy.JOURNEY_FELL_YOU, "The player's own fall reads the same online and solo")
	_check(PlayerCopy.from_canonical(Simulation.FELL_FRIEND) == PlayerCopy.JOURNEY_FELL_FRIEND and PlayerCopy.from_canonical(Simulation.FELL_FRIEND, true) == PlayerCopy.JOURNEY_FELL_MEMORY, "The memory's fall says your friend online and your memory solo")
	var hint: String = level.stages[1].hint_b
	_check(PlayerCopy.from_canonical(hint) == PlayerCopy.TURN_OF_THE_TIDE_V2_SLACK_HINT_B and PlayerCopy.from_canonical(hint, true) == PlayerCopy.TURN_OF_THE_TIDE_V2_SLACK_HINT_B_SOLO, "Slack Water's hint names your friend online and your memory solo")
	# The HUD reads the stage copy, the player's own line, through the same call.
	var shown := str(Registry.stage_presentation(KEY, level.stages[1]).hint_b)
	_check(PlayerCopy.from_canonical(shown) == PlayerCopy.TURN_OF_THE_TIDE_V2_SLACK_HINT_B and PlayerCopy.from_canonical(shown, true) == PlayerCopy.TURN_OF_THE_TIDE_V2_SLACK_HINT_B_SOLO, "The shown Slack Water hint also names your memory solo")

func _source(ops: Array) -> Simulation:
	var a := Simulation.new()
	a.reset(level, SET, initial, {}, "a")
	Tide.play(a, ops)
	_check(a.can_commit(), "The stage-one memory commits")
	return a

func _receiver(first: Dictionary) -> Simulation:
	var b := Simulation.new()
	_check(b.reset(level, SET, initial, first, "b"), "The second turn starts beside the memory")
	return b

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
