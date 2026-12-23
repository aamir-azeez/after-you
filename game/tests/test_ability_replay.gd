extends "res://tests/ability_witness.gd"
## How a turn that used an ability plays back (ability_turn.gd note_sleep, ability_effects,
## core/physical/abilities.gd dozing_at). Every use is recorded (the header's "uses"), so the
## replayed pip takes the same use on the same tick, with the same events (the one source of its
## cue and its burst), and a Sleep dozes in the replay as it did live.

func _suite() -> String:
	return "replayfx"

## The events each tick of `inputs` played on `sim` raised, by tick played.
func _events_of(sim: RefCounted, inputs: Array) -> Dictionary:
	var seen := {}
	for input: Dictionary in inputs:
		var state: Dictionary = sim.step(input)
		seen[int(sim.tick)] = state.events.duplicate()
	return seen

func _replayfx() -> void:
	_frames()
	_sleep_pose()
	_uses_replay()

## dozing_at reads the doze off the recorded frames, for Sleep only.
func _frames() -> void:
	var span := int(Abilities.SLEEP_SECONDS * Abilities.TICK_RATE)
	var frames: Array = []
	for index in range(span + 60): frames.append({})
	frames[0][Abilities.WORN] = {"id": Catalog.SLEEP, "level": 1}
	frames[5][Abilities.USE] = []
	_check(not Abilities.dozing_at(frames, 5) and Abilities.dozing_at(frames, 6), "The doze starts the tick after the use")
	_check(Abilities.dozing_at(frames, 5 + span) and not Abilities.dozing_at(frames, 6 + span), "It lasts SLEEP_SECONDS")
	frames[40]["move_x"] = 0.5
	_check(Abilities.dozing_at(frames, 40) and not Abilities.dozing_at(frames, 41), "The first input after it wakes the pip")
	frames[40] = {}
	for other: String in [Catalog.SWAP, Catalog.THROW, Catalog.LIFESAVER]:
		frames[0][Abilities.WORN] = {"id": other, "level": 1}
		_check(not Abilities.dozing_at(frames, 20), "%s never dozes" % other)
	_check(not Abilities.dozing_at([], 3) and not Abilities.dozing_at(frames, 0) and not Abilities.dozing_at(frames, frames.size() + 1), "No frames, no tick and a tick past the turn are awake")

## A friend's recorded Sleep dozes its pip beside a live turn, tick for tick, and wakes it.
func _sleep_pose() -> void:
	var one := _sim(level)
	_wear(one, Catalog.SLEEP, 1)
	_still(one, 4)
	_check(_use(one), "The first pip sleeps")
	var used := int(one.tick) - 1
	_still(one, 40)
	var a := _export(one)
	var two := _sim(level, a)
	var actor := GDScript.new()
	actor.source_code = "extends Node3D\nvar posed: StringName = &\"rest\"\nvar woke := 0\nfunc pose() -> StringName: return posed\nfunc set_pose(value: StringName, _params: Dictionary = {}, _now: bool = false) -> void: posed = value\nfunc play_wake(_reduced: bool) -> void:\n\tposed = &\"rest\"\n\twoke += 1\n"
	actor.reload()
	var stage := GDScript.new()
	stage.source_code = "extends Node3D\nvar actors := {}\n"
	stage.reload()
	var sound := GDScript.new()
	sound.source_code = "extends Node\nvar cues := []\nfunc play_fixed_cue(key: String, _variant: int = 0, _lift: int = 0) -> void: cues.append(key)\n"
	sound.reload()
	var app := Preview.new()
	app.sim = two
	app.running = true
	app.mode = "play"
	app.world = stage.new()
	app.soundscape = sound.new()
	var friend: Node3D = actor.new()
	app.world.actors = {str(two.memory_slot): friend}
	_wear(two, "")
	var timeline := {}
	for _step in range(int(a.duration_ticks) + 2):
		var state: Dictionary = two.step({})
		app.ability_turn.note_sleep(state)
		timeline[int(two.tick)] = friend.pose()
	var played := int(two.tick)
	_check(timeline[used - 1] == &"rest" and timeline[used + 2] == &"doze", "The friend's pip dozes from its use's tick (%s then %s)" % [timeline[used - 1], timeline[used + 2]])
	_check(timeline[played - 1] == &"doze" or friend.woke == 1, "It dozes through the rest of its turn or wakes once")
	app.sim = two
	app.world.free()
	app.soundscape.free()
	friend.free()
	app.free()

## Each ability's use replays on the tick it was made, raising the events its cue and burst read.
func _uses_replay() -> void:
	var lines := [[Catalog.SLEEP, [], "ability:sleep:p0"], [Catalog.SWAP, [], "ability:swap:p0"], [Catalog.THROW, [50, 0], "ability:throw:p0"]]
	for line: Array in lines:
		var one := _sim(level)
		_wear(one, str(line[0]), 1)
		if line[0] == Catalog.THROW:
			_fetch(one)
			_go(one, [-150, 60])
		_still(one, 3)
		var at := int(one.tick) + 1
		_check(_use(one, line[1]), "%s is taken live" % line[0])
		_still(one, 30)
		var a := _export(one)
		_check(_replays(a).valid and str(a[Abilities.RECORD_KEY].uses).begins_with("%d" % (at - 1)), "%s's use is in the record, at the tick it was made" % line[0])
		var inputs: Array = proof.expand_recording_inputs(a)
		var replay := _sim(level)
		var seen := _events_of(replay, inputs)
		_check(str(line[2]) in seen[at], "Replayed, %s raises %s on the same tick" % [line[0], line[2]])
		if line[0] == Catalog.THROW:
			_check(seen.values().any(func(events: Array) -> bool: return "item_thrown:pipsport" in events), "The replayed throw sends the item (the trail's start)")
	var definition := _ferry_level()
	var first := _sim(definition)
	_wear(first, "")
	_still(first, 300)
	_fetch(first)
	_still(first, 10)
	var a := _export(first)
	var saved := _ferry_fall(definition, a, Catalog.LIFESAVER)
	var popped := int(saved.tick)
	_still(saved, 20)
	if saved.can_pass(): saved.pass_turn()
	var b := _export(saved)
	var again := _sim(definition, a)
	var seen := _events_of(again, proof.expand_recording_inputs(b) as Array)
	_check("lifesaved:p1" in seen.get(popped, []), "The lifesaver's save replays on the tick it was made (the pop and its cue)")
