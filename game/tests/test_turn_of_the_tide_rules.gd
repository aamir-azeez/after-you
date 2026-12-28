extends SceneTree
## turn-of-the-tide@3 on the open tide rules (core/physical/open_controls.gd
## OPEN_TURNS_TIDE_RULES_VERSION), played with real inputs:
## - the definition pins those rules, keeps no crossing on entry and closes in
##   `closing_ticks`;
## - the stepping stones left high by a low tide drown no one: a pip on one as
##   it shuts stays up there with Finish held, and walking off it falls where
##   it stood, live or as the memory, ending the turn as a drowning does and
##   replaying exactly;
## - the drowned and fell lines read "you", "your friend", or solo "your
##   memory";
## - Slack Water's hint names your friend online and your memory solo;
## - the action button says Pull chain at a chain winch and Pull bar at a bar
##   bolt (descriptor "lever_actions"), and keeps the simulation's words
##   everywhere else.
const KEY := "turn-of-the-tide@3"
const Registry = preload("res://services/chapter_registry.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const Walk = preload("res://tests/cooperative_witness.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SET := "set-the-tide"
## The beach start to the first mill steps, then the tide wheel.
const APPROACH := [["w", [-320, 352]], ["w", [160, 352]], ["w", [160, -352]], ["w", [256, -352]]]
const T := ["t"]
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var level := Registry.definition(KEY)
	var digest := Canonical.digest(level)
	_definition(level)
	_left_high()
	_lines(level)
	_lever_words()
	_check(Canonical.digest(Registry.definition(KEY)) == digest, "Playing never changes the definition")
	print("TURN OF THE TIDE RULES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _definition(level: Dictionary) -> void:
	_check(int(level.simulation_version) == OpenControls.OPEN_TURNS_TIDE_RULES_VERSION and Registry.supported_rules(KEY) == [OpenControls.OPEN_TURNS_TIDE_RULES_VERSION, OpenControls.BONK_TIDE_RULES_VERSION], "@3 pins the open tide rules and plays nothing else but those with pips that bonk")
	_check(int(level.closing_ticks) == 25, "A closing crossing keeps its floor 25 ticks")
	for stage: Dictionary in level.stages:
		_check(stage.entry_latch_routes.is_empty(), "No crossing in %s is kept on entry" % stage.id)

## Plays `ops` ("w" walks to a point, "t" taps, "n" waits); returns why one
## could not be played, or "".
func _play(sim: RefCounted, ops: Array) -> String:
	for index in range(ops.size()):
		var op: Array = ops[index]
		if sim.finished or not sim.error.is_empty(): return "op %d: the turn ended (%s)" % [index, sim.error]
		match str(op[0]):
			"w": Walk.walk(sim, op[1])
			"t": Walk.tap(sim)
			"n": Walk.wait_ticks(sim, int(op[1]))
	return ""

## The memory turns the tide to half, waits while the live pip walks onto the
## first stones, then turns it high and low. The stones shut left high, not
## under water: the pip stays up there and Finish is held, saying why; walking
## off, it falls where it stood, the turn ends as a drowning does and replays
## exactly. Then a memory the live pip's tide leaves high on the stones falls
## when its recording walks on.
func _left_high() -> void:
	var open_level := Registry.definition(KEY)
	var start := Registry.initial_checkpoint(KEY)
	var a := Simulation.new()
	a.reset(open_level, SET, start, {}, "a")
	var trouble := _play(a, APPROACH + [T, ["n", 420], T, T, ["n", 90]])
	_check(trouble.is_empty() and a._mechanisms.controls.tide == "low" and a.can_commit(), "The memory turns the tide to half, waits, then turns it high and low (%s)" % trouble)
	var first: Dictionary = a.export_recording()
	var b := Simulation.new()
	b.reset(open_level, SET, start, first, "b")
	while not b.finished and not bool(b._routes.get("stones-1", false)): b.step({})
	trouble = _play(b, [["w", [-176, 416]], ["w", [-176, 0]], ["w", [0, 0]]])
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
	trouble = _play(memory, APPROACH + [T, ["w", [160, -352]], ["w", [160, 0]], ["w", [0, 0]], ["n", 120], ["w", [-250, 0]]])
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

func _lines(level: Dictionary) -> void:
	_check(PlayerCopy.from_canonical(Simulation.DROWNED_YOU) == PlayerCopy.JOURNEY_DROWNED_YOU and PlayerCopy.from_canonical(Simulation.DROWNED_YOU, true) == PlayerCopy.JOURNEY_DROWNED_YOU, "The player's own drowning reads the same online and solo")
	_check(PlayerCopy.from_canonical(Simulation.DROWNED_FRIEND) == PlayerCopy.JOURNEY_DROWNED_FRIEND and PlayerCopy.from_canonical(Simulation.DROWNED_FRIEND, true) == PlayerCopy.JOURNEY_DROWNED_MEMORY, "The memory's drowning says your friend online and your memory solo")
	_check(PlayerCopy.from_canonical(Simulation.FELL_YOU) == PlayerCopy.JOURNEY_FELL_YOU and PlayerCopy.from_canonical(Simulation.FELL_YOU, true) == PlayerCopy.JOURNEY_FELL_YOU, "The player's own fall reads the same online and solo")
	_check(PlayerCopy.from_canonical(Simulation.FELL_FRIEND) == PlayerCopy.JOURNEY_FELL_FRIEND and PlayerCopy.from_canonical(Simulation.FELL_FRIEND, true) == PlayerCopy.JOURNEY_FELL_MEMORY, "The memory's fall says your friend online and your memory solo")
	# The HUD reads the stage copy, the player's own line, through this call.
	var shown := str(Registry.stage_presentation(KEY, level.stages[1]).hint_b)
	_check(PlayerCopy.from_canonical(shown) == PlayerCopy.TURN_OF_THE_TIDE_V2_SLACK_HINT_B_SHOWN and PlayerCopy.from_canonical(shown, true) == PlayerCopy.TURN_OF_THE_TIDE_V2_SLACK_HINT_B_SHOWN, "Slack Water's hint names the other pip's player, online and solo")

## The action button names what the pip pulls at Slack Water's chains and bars
## (descriptor "lever_actions"); every other lever, and every other action,
## keeps the simulation's words, which never change.
func _lever_words() -> void:
	var screen: Node = load("res://relay_preview.gd").new()
	screen.chapter_key = KEY
	var words := func(kind: String, target: String) -> String:
		var display: Dictionary = {"context_action": {"id": kind, "label": "Pull lever" if kind == "lever" else "Light lantern", "enabled": true, "target_id": target}}
		return str(screen._name_lever_action(display).context_action.label)
	_check(words.call("lever", "boom-chain") == PlayerCopy.TURN_OF_THE_TIDE_PULL_CHAIN and words.call("lever", "punt-chain") == "Pull chain", "At a chain the button says Pull chain")
	_check(words.call("lever", "gate-bar") == PlayerCopy.TURN_OF_THE_TIDE_PULL_BAR and words.call("lever", "sea-bar") == "Pull bar" and words.call("lever", "stone-bar") == "Pull bar", "At a bar the button says Pull bar (the stone bar is a bolt on its stones)")
	_check(words.call("lever", "boom-pin") == "Pull lever" and words.call("lever", "punt-line") == "Pull lever" and words.call("ring", "harbour-lantern") == "Light lantern", "Every other lever and action keeps its words")
	screen.free()

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
