extends SceneTree
## Low gravity (core/physical/low_gravity.gd), on the first space level (content/space/level_01.gd): what the one value
## scales, heads, the record's header, a hand-off in mid-air that replays exactly, and how far and how high a jump goes, which is
## what the level check reckons with (tests/space/reach.gd). Every space level is checked in test_space_levels.gd.
const Play = preload("res://tests/space/play.gd")
const Registry = preload("res://services/chapter_registry.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const Proof = preload("res://core/physical/two_pair_proof.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
const RecordingPrimitives = preload("res://core/physical/recording_primitives.gd")
const KEY := "space-01@1"
var checks := 0
var failures := 0
var level: Dictionary

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	Registry.new_runs_bonk = true # A level of now, not a recorded one (tests/recorded_rules.gd).
	level = Registry.definition(KEY)
	_data()
	_far()
	_heads()
	_header()
	_mid_air()
	_boosted()
	_on_the_way()
	print("LOW GRAVITY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _data() -> void:
	var plain := Catalog.definition("first-steps@2")
	_check(LowGravity.plan(plain, plain.stages[0], []).is_empty() and LowGravity.slowed(plain, 90) == 90, "A level without the field has none of it")
	var low := LowGravity.plan(level, level.stages[0], [])
	_check(int(low.rise) == 100 and int(low.ticks) == 47 and int(low.up) == 23 and LowGravity.rise(low, 23) == 100 and LowGravity.rise(low, 47) == 0, "At a fifth of the gravity a jump goes a metre up in 23 ticks and is down in 47")
	_check(LowGravity.slowed(level, 80) == 181, "A throw takes the square root of that longer")
	_check(not Registry.keys().has(KEY) and Registry.definition(KEY).has("gravity"), "No list shows a space level until they are released; the editor opens it by key")

## The furthest a jump goes, level and off a height, is what reach_cm() says, never more.
func _far() -> void:
	var low := LowGravity.plan(level, level.stages[0], [])
	for up: int in [80, 50, 0, -100, -200]:
		var play := Play.turn(KEY, "", [], {}, {"p0": _at(-900, 250)})
		# On nothing but air: the flight alone, down to `up` over where it began.
		play.sim._low = play.sim._low.merged({"floors": [], "drums": [], "boxes": [], "lowest": -2000}, true)
		play.give({"jump": true, "move_x": 1.0})
		var began := Vector2i.ZERO
		var far := 0
		for _tick in range(400):
			play.give({"move_x": 1.0})
			var me: Dictionary = play.me()
			if not me.has("air") or play.sim.finished: break
			if int(me.air[0]) == 1: began = Vector2i(int(me.x), int(me.height))
			if int(me.height) >= up and int(me.air[0]) > 0: far = int(me.x) + 900
		var said := LowGravity.reach_cm(low, up)
		print("  a floor %+d cm: a jump lands up to %d cm away (reckoned %d)" % [up, far, said])
		_check(far <= said and far > said - 90, "A jump to %+d cm goes %d cm, reckoned %d" % [up, far, said])
	_check(LowGravity.reach_cm(low, 101) < 0, "Nothing over a metre up")

func _mid_air() -> void:
	# Turn 2 is in mid-air as turn 1's time runs out, so turn 3 takes over a world with a pip in flight.
	var a := Play.turn(KEY)
	a.go(Vector2(-560, 250))
	var one := _json(a.sim.export_recording())
	var b := Play.turn(KEY, "", [one])
	b.until(int(one.duration_ticks) - 30)
	b.jump(Vector2(-600, 200))
	b.idle(20)
	var two := _json(b.sim.export_recording())
	var c := Play.turn(KEY, "", [one, two])
	_check(c.friend().has("air"), "Turn 3 takes over with the friend in mid-air: %s" % [c.friend()])
	c.jump(Vector2(-300, 260))
	c.idle(40)
	_replays([one, two, _json(c.sim.export_recording())])

## Two skilled jumps in a row and a third press that does nothing: turn 3 takes over from where they led, and all of it replays.
func _boosted() -> void:
	var a := Play.turn(KEY)
	a.go(Vector2(-560, 250))
	a.idle(200)
	for _time in range(3): a.jump(Vector2(-560, 250))
	var one := _json(a.sim.export_recording())
	var b := Play.turn(KEY, "", [one])
	b.until(70)
	b.go(Vector2(-700, 250))
	_check(b.jump(Vector2(-560, 250)) == "on:p0", "It gets on its friend's head: %s" % [b.me()])
	var boosts := 0
	while b.sim.tick < b.sim.replay_ticks():
		var friend: Dictionary = b.friend()
		b.give({"jump": true} if friend.has("air") and int(friend.air[0]) == int(b.sim._low.ticks) / 2 else {})
		boosts += int("boosted:p1" in b.sim.snapshot().events)
	_check(boosts == 2, "Two of its three presses at the top are jumps: %d" % boosts)
	var led: Dictionary = b.me().duplicate(true)
	b.idle(20)
	var two := _json(b.sim.export_recording())
	var c := Play.turn(KEY, "", [one, two])
	_check(str(led.surface_id) == "on:p0" and c.friend() == led, "Turn 3 finds it where the jumps led: %s, %s" % [c.friend(), led])
	c.jump(Vector2(-300, 260))
	c.idle(40)
	_replays([one, two, _json(c.sim.export_recording())])

func _replays(turns: Array) -> void:
	var begin := Catalog.initial_checkpoint(level)
	var proof := Proof.new(Catalog, Simulation, Registry.preferred_rules(KEY), Simulation.CURRENT_SIMULATION_VERSION)
	for index in range(turns.size()):
		var prior: Dictionary = turns[index - 1] if index > 0 else {}
		for kept: bool in [true, false]:
			MemoryTrace.enabled = kept
			MemoryTrace.clear()
			var checked: Dictionary = proof._verify_raw(level, turns[index], begin, prior, turns.slice(0, maxi(0, index - 1)))
			_check(checked.valid, "Turn %d replays exactly, kept world %s (%s)" % [index + 1, kept, checked.get("error", "")])
	MemoryTrace.enabled = true

func _heads() -> void:
	var near := {"p0": _at(0, 200), "p1": _at(-160, 200)}
	var alone := Play.turn(KEY, "", [], {}, near)
	_check(alone.jump(Vector2(0, 30)) == "yard", "One jump from the yard comes back down to the yard")
	var a := Play.turn(KEY, "", [], {}, near)
	a.idle(100)
	for _step in range(20): a.give({"move_x": 1.0})
	a.idle(200)
	var one: Dictionary = a.sim.export_recording()
	var b := Play.turn(KEY, "", [one], {}, near)
	_check(b.jump(Vector2(0, 200)) == "on:p0", "A jump comes down on the friend's head: %s" % [b.me()])
	var stood: Dictionary = b.me().duplicate()
	b.until(130)
	_check(str(b.me().surface_id) == "on:p0" and int(b.me().x) > int(stood.x) + 60, "Its walk carries whoever stands on it: %s" % [b.me()])
	_check(int(b.friend().x) == int(a.sim._players.p0.x), "And walks as it was played: %s" % [b.friend()])
	var c := Play.turn(KEY, "", [one], {}, near)
	c.jump(Vector2(0, 200))
	_check(c.jump(Vector2(0, 20)) == "shelf", "From the head the shelf is a jump away: %s" % [c.me()])
	var d := Play.turn(KEY, "", [], {}, {"p0": _at(-430, 190), "p1": near.p1})
	d.press()
	_check(d.sim.holds_item("p0"), "It picks the parcel up")
	d.give({"jump": true})
	_check(not d.me().has("air") and "jump_full:p0" in d.sim.snapshot().events, "Hands that carry can't jump, and it says so")

func _header() -> void:
	_check(LowGravity.parse(LowGravity.header([3, 40, 700])) == [3, 40, 700], "The header reads back")
	for bad: Variant in ["", "a", "3,5", "03", "9,3", "50", 4, "1, 9"]: _check(not LowGravity.header_error(bad, 50).is_empty(), "%s is no header" % [bad])
	var play := Play.turn(KEY)
	play.idle(5)
	_check(not play.sim.export_recording().has(LowGravity.RECORD_KEY), "A turn without a jump has none")
	for _press in range(8): play.give({"jump": true})
	_check(play.sim.export_recording().get(LowGravity.RECORD_KEY) == "5,11", "A held press is one press: %s" % [play.sim.export_recording().get(LowGravity.RECORD_KEY)])
	var frames := RecordingPrimitives.expand_recording_inputs(play.sim.export_recording())
	_check(frames[5].get("jump") == true and not frames[6].has("jump"), "And comes back on its tick")

## A jump on a deck under way goes along with it, and a step off a deck's edge floats down like one off a floor's.
func _on_the_way() -> void:
	var play := Play.turn(KEY, "", [], {}, {"p0": {"x": 180, "z": 140, "height": 0, "surface_id": "rock-low"}})
	play.sim._decks["rock"] = {"from": [100, 1060, 0], "done": 0, "ticks": 188}
	play.idle(10)
	var from := LowGravity.actual(play.sim, "p0")
	play.give({"jump": true})
	for _tick in range(100):
		if not play.me().has("air"): break
		play.idle(1)
	_check(str(play.me().surface_id) == "rock-low" and absi(int(play.me().z) - 140) <= 6 and LowGravity.actual(play.sim, "p0").z < from.z - 200, "A jump on a moving deck comes down on the same spot of it: %s from %s" % [play.me(), from])
	var off := Play.turn(KEY, "", [], {}, {"p0": {"x": 180, "z": 140, "height": 175, "surface_id": "rock-high"}, "p1": {"x": 0, "z": -50, "height": 175, "surface_id": "shelf"}})
	for _tick in range(90): off.give({"move_x": -1.0, "move_z": 0.3})
	_check(str(off.me().surface_id) == "yard", "A step off a high deck floats down to the floor below: %s" % [off.me()])

## A flight goes where its car goes each tick, on the luggage train (space level 4): jumped from just before the train
## stops, or turns back, it still comes down on the same spot of the same car.
func _train_changes() -> void:
	for case: Array in [["stops", 65, false], ["turns back", 30, true]]:
		var play := Play.turn("space-04@1", "", [], {}, {"p0": {"x": 95, "z": -120, "height": 0, "surface_id": "flat-home"}, "p1": {"x": -150, "z": 40, "height": 0, "surface_id": "platform"}})
		play.idle(int(case[1]))
		var spot: int = LowGravity.actual(play.sim, "p0").x - play.deck_x("flat")
		play.give({"jump": true})
		play.idle(6)
		if case[2]: play.sim._players.p1.z = 250 # Off the board: the train rolls back.
		var went: Array = [play.deck_x("flat")]
		for _tick in range(100):
			if not play.me().has("air"): break
			play.idle(1)
			went.append(play.deck_x("flat"))
		var changed: bool = went[-1] < went.max() if case[2] else went[-1] == 720 and went[-2] == 720 and went[0] < 720
		var now: int = LowGravity.actual(play.sim, "p0").x - play.deck_x("flat")
		_check(changed and str(play.me().surface_id).begins_with("flat-") and absi(now - spot) <= 6, "A jump just before the train %s comes down on the same spot of its car: %d then %d, %s, the car %s" % [case[0], spot, now, play.me(), went])

static func _at(x: int, z: int) -> Dictionary:
	return {"x": x, "z": z, "height": 0, "surface_id": "yard"}

static func _json(value: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(value))

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
		print("FAIL: " + label)
