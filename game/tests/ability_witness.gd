extends SceneTree
## The pip abilities (core/physical/abilities.gd, services/ability_catalog.gd)
## played on the carried items witness level (tests/carried_items_level.gd),
## one part per suite (test_ability_<part>.gd names its own):
## - sleep: a use rests it by its level in world ticks and changes nothing
##   else (the same turn without it plays the same world on every tick, and
##   records the same inputs); the doze (presentation/memory_wait.gd sleep)
##   runs the wait and wakes to play on, at the memory's end or on a tap;
## - swap: armed in the first pip's turn, it fires at the next turn's hand-off
##   (tick M, the first pip's replay over): both pips put down what they hold
##   and trade places, the turn after starts from there, and a turns rest
##   counts own turns;
## - throw: the item flies Abilities.throw_target away and lands in a free item
##   spot whose ring it comes down in, on ground, or is lost (the "thrown" card);
##   nothing held or nothing worn takes no use; it rests 150 s at level 1;
## - lifesaver: a pip whose crossing shuts under it pops back on the last
##   ground it stood on and plays on, and the same turn without it falls;
## - record: the record's one "ability" key (header, parse, errors, frames),
##   inputs checked, every turn above replayed through the proof equal to the
##   live turn, a changed use refused, the equip seam and the "thrown" card.
const Simulation = preload("res://core/journey/simulation.gd")
const Runtime = preload("res://core/physical/runtime.gd")
const Proof = preload("res://core/physical/two_pair_proof.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const Abilities = preload("res://core/physical/abilities.gd")
const Catalog = preload("res://services/ability_catalog.gd")
const Level = preload("res://tests/carried_items_level.gd")
const Preview = preload("res://relay_preview.gd")
const AbilityButton = preload("res://presentation/ability_button.gd")
const Solid = preload("res://core/solid_footprint.gd")
const Fx = preload("res://presentation/kit/ability_fx.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")
const FirstSteps = preload("res://core/journey/first_steps_v2_catalog.gd")
const JourneyCatalog = preload("res://core/journey/stage_catalog.gd")
const WishingWell = preload("res://core/journey/the_wishing_well_v2_catalog.gd")
const ThrowAim = preload("res://presentation/throw_aim.gd")
const Navigation = preload("res://core/cooperative/navigation.gd")
const Registry = preload("res://services/chapter_registry.gd")
const RULES := OpenControls.PIECES_RULES_VERSION
const STAGE := "hand-up"
const POST := [-350, 60]

var checks := 0
var failures := 0
var level: Dictionary
var start: Dictionary
var proof: RefCounted

func _initialize() -> void: _run.call_deferred()

## The part this suite runs.
func _suite() -> String:
	return ""

func _run() -> void:
	level = Level.definition()
	start = Level.initial_checkpoint(level)
	proof = Proof.new(Level, Simulation, RULES, Simulation.CURRENT_SIMULATION_VERSION)
	await call("_" + _suite())
	print("ABILITY %s: %d checks, %d failures" % [_suite().to_upper(), checks, failures])
	quit(1 if failures else 0)

# --- Helpers -----------------------------------------------------------------------

func _sim(definition: Dictionary, prior: Dictionary = {}, chain: Array = []) -> RefCounted:
	var sim := Simulation.new()
	sim.simulation_version = int(definition.simulation_version)
	sim.packed_recordings = true
	sim._reset_trusted(definition, STAGE, Level.initial_checkpoint(definition), prior, "a" if prior.is_empty() else "b", chain)
	return sim

## The turn's first tick, wearing `id` at `at_level` ({} when `id` is empty).
func _wear(sim: RefCounted, id: String, at_level: int = 1) -> void:
	sim.step({} if id.is_empty() else {Abilities.WORN: {"id": id, "level": at_level}})

## A use of the live pip's ability with `args`; true when the rules took it.
func _use(sim: RefCounted, args: Array = []) -> bool:
	var slot := str(sim.active_slot)
	var state: Dictionary = sim.step({Abilities.USE: args})
	return state.events.any(func(event: String) -> bool: return event.begins_with("ability:") and event.ends_with(":" + slot))

## Walks the live pip to `target`, x first then z; stops when it stops moving.
func _go(sim: RefCounted, target: Array) -> void:
	for axis: String in ["x", "z"]:
		var stuck := 0
		for _step in range(400):
			if sim.finished: return
			var player: Dictionary = sim._players[sim.active_slot]
			var distance := int(target[0 if axis == "x" else 1]) - int(player[axis])
			if absi(distance) <= 1: break
			var before := Vector2i(int(player.x), int(player.z))
			sim.step({"move_" + axis: clampf(float(distance) / 8.0, -1.0, 1.0)})
			var after: Dictionary = sim._players[sim.active_slot]
			stuck = stuck + 1 if Vector2i(int(after.x), int(after.z)) == before else 0
			if stuck >= 3: break

## A press: a still tick, then the button.
func _tap(sim: RefCounted) -> void:
	sim.step({})
	sim.step({"interact": true})

## Steps still until every thrown item has come to rest (its arc and any slide), then 2 more.
func _land(sim: RefCounted) -> void:
	for _step in range(400):
		if sim.finished or sim._flights.is_empty(): break
		sim.step({})
	_still(sim, 2)

func _still(sim: RefCounted, count: int) -> void:
	for _step in range(count):
		if sim.finished: return
		sim.step({})

func _until(sim: RefCounted, at: int) -> void:
	while int(sim.tick) < at and not sim.finished: sim.step({})

## The live pip fetches the pipsport from the post box.
func _fetch(sim: RefCounted) -> void:
	_go(sim, POST)
	_tap(sim)
	_check(sim.snapshot().players[sim.active_slot].carrying == "pipsport", "The live pip picks up the pipsport")

func _export(sim: RefCounted) -> Dictionary:
	return _json(sim.export_recording())

## `record` replayed through the proof (core/physical/two_pair_proof.gd).
func _replays(record: Dictionary, prior: Dictionary = {}, chain: Array = []) -> Dictionary:
	return proof._verify_raw(level, record, start, prior, chain)

## Where both pips stand and every item rests, as the world shows them.
func _scene(sim: RefCounted) -> Dictionary:
	var state: Dictionary = sim.snapshot()
	return {"players": state.players, "items": sim._mechanisms.items}

## `record` with its hash made again, as a tampered upload would carry.
func _rehashed(record: Dictionary) -> Dictionary:
	record.erase("recording_hash")
	record["recording_hash"] = Runtime.recording_hash(record)
	return record

func _json(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL: " + message)

# --- Sleep -------------------------------------------------------------------------

func _sleep() -> void:
	# A first turn: the use rests 12 s at level 3, counted in world ticks.
	var one := _sim(level)
	_wear(one, Catalog.SLEEP, 3)
	_check(one.ability_ready() and one.ability_view().p0.resting == 0.0, "Worn, Sleep starts ready")
	_check(_use(one), "Sleep is taken")
	var rest := Catalog.cooldown(Catalog.SLEEP, 3) * Abilities.TICK_RATE
	_check(not one.ability_ready() and is_equal_approx(one.ability_view().p0.resting, 1.0), "Just used, it rests")
	_check(not _use(one), "A resting Sleep takes no use")
	# The refused use above was the rest's first tick.
	_still(one, rest - 2)
	_check(not one.ability_ready(), "It still rests a tick before its %d ticks are up" % rest)
	_still(one, 1)
	_check(one.ability_ready(), "It is ready again %d ticks after the use" % rest)
	# The first pip then fetches the pipsport, so its replay changes the world.
	_fetch(one)
	_still(one, 20)
	var a := _export(one)
	_check(a.get(Abilities.RECORD_KEY) == _json({"code": Catalog.code(Catalog.SLEEP), "level": 3, "uses": "1"}), "The record keeps the one use the rules took (%s)" % str(a.get(Abilities.RECORD_KEY)))
	# Turn 2: the second pip sleeps through turn 1's replay; the world is the one a still pip sees.
	var slept := _sim(level, a)
	var awake := _sim(level, a)
	_wear(slept, Catalog.SLEEP, 1)
	_wear(awake, Catalog.SLEEP, 1)
	_check(slept.can_end_early() and _use(slept), "The second pip sleeps while turn 1 replays")
	awake.step({})
	var same := true
	while not slept.finished and int(slept.tick) < slept.replay_ticks() + 20:
		slept.step({})
		awake.step({})
		same = same and _scene(slept) == _scene(awake)
	_check(same, "Sleep changes no replay: both pips and every item match the turn without it on every tick")
	if slept.can_pass(): slept.pass_turn()
	if awake.can_pass(): awake.pass_turn()
	var with_sleep := _export(slept)
	var without := _export(awake)
	_check(slept._actions == awake._actions and slept.tick == awake.tick and slept.complete == awake.complete, "Nor the turn's inputs, length or outcome: only its ability key differs")
	_check(_replays(with_sleep, a).valid, "The turn with Sleep replays (%s)" % str(_replays(with_sleep, a).get("error", "")))
	# Sleep is usable at any moment of the turn: also once the friend's replay is over, with nothing playing beside it.
	var late := _sim(level, a)
	_wear(late, Catalog.SLEEP, 1)
	_until(late, late.replay_ticks() + 5)
	_check(not late.can_end_early() and _use(late), "Sleep is taken after the friend's replay is over")
	_check(_replays(_export(late), a).valid, "That turn replays too")
	_doze()

## The doze (memory_wait.gd sleep): the wait runs and the pip plays on after.
func _doze() -> void:
	var MemoryWait: GDScript = load("res://presentation/memory_wait.gd")
	var span := int(MemoryWait.SLEEP_SECONDS * MemoryWait.TICK_RATE)
	var wait: RefCounted = MemoryWait.new()
	wait.begin("b", 100)
	wait.sleep({"tick": 10})
	_check(wait.sleeping() and wait.waiting() and not wait.ended_early(), "Sleep dozes and waits, and the turn is not ended")
	wait.step({"tick": 60}, {}, true)
	_check(wait.sleeping() and wait.remaining_ratio() > 0.0, "It dozes on while the memory plays")
	wait.step({"tick": 100}, {}, true)
	_check(wait.sleeping() and wait.waiting(), "The friend's turn ending does not wake it")
	wait.step({"tick": 10 + span - 1}, {}, true)
	_check(wait.sleeping() and wait.last_waiting_tick() == 10 + span - 1, "It dozes to its last tick")
	wait.step({"tick": 10 + span}, {}, true)
	_check(not wait.sleeping() and not wait.waiting(), "It wakes to play on after its own time")
	wait.begin("b", 100)
	wait.sleep({"tick": 10})
	wait.wake_up()
	_check(not wait.sleeping() and not wait.waiting(), "A tap wakes it early")
	# Any moment of the turn: after the memory is over, and in a first turn with no memory at all.
	for role: Array in [["b", 100, 150], ["a", 0, 10]]:
		wait.begin(role[0], role[1])
		wait.sleep({"tick": role[2]})
		_check(wait.sleeping() and wait.waiting(), "Sleep dozes in role %s at tick %d" % [role[0], role[2]])
		wait.step({"tick": int(role[2]) + 40}, {}, true)
		_check(wait.sleeping() and wait.remaining_ratio() > 0.0, "It dozes on with no friend's replay running")
		wait.step({"tick": int(role[2]) + span}, {}, true)
		_check(not wait.sleeping() and not wait.waiting(), "It wakes after its own time (role %s)" % role[0])
	# By default no speed-up: Skip to end is not offered, so Always skip waits leaves it be.
	wait.begin("a", 0)
	wait.auto_skip = true
	wait.sleep({"tick": 10})
	_check(not wait.auto_skip_due(), "A Sleep doze is not skipped by Always skip waits")
	# A stage that closes under the doze wakes it.
	wait.begin("a", 0)
	wait.sleep({"tick": 10})
	wait.step({"tick": 50, "complete": true}, {}, true)
	_check(not wait.sleeping() and not wait.waiting(), "A closed stage wakes it")

# --- Swap --------------------------------------------------------------------------

func _swap() -> void:
	var one := _sim(level)
	_wear(one, Catalog.SWAP, 3)
	_fetch(one)
	_check(_use(one) and one.ability_view().p0.armed, "Swap is armed in the first pip's turn")
	_check("swapped" not in one.snapshot().events and not _use(one), "Nothing swaps in the turn itself, and an armed swap takes no use")
	_still(one, 20)
	var a := _export(one)
	_check(_replays(a).valid, "The first turn replays (%s)" % str(_replays(a).get("error", "")))
	var two := _sim(level, a)
	_wear(two, "")
	var length := int(a.duration_ticks)
	_until(two, length - 1)
	var before := _scene(two)
	_check("swapped" not in two.snapshot().events and before.players.p0.carrying == "pipsport", "Up to the hand-off the first pip's replay still holds the pipsport")
	var state: Dictionary = two.step({})
	var after := _scene(two)
	_check("swapped" in state.events and int(two.tick) == two.replay_ticks(), "The swap fires at the hand-off, tick M (%d)" % two.replay_ticks())
	var p0_was: Dictionary = before.players.p0
	var p1_was: Dictionary = before.players.p1
	_check(int(after.players.p0.x) == int(p1_was.x) and int(after.players.p0.z) == int(p1_was.z) and int(after.players.p1.x) == int(p0_was.x) and int(after.players.p1.z) == int(p0_was.z), "The two pips trade places")
	var item: Dictionary = after.items.pipsport
	_check(str(item.holder).is_empty() and str(item.surface_id) == "dock" and absi(int(item.x) - int(p0_was.x)) <= 30 and after.players.p1.carrying == "" and after.players.p0.carrying == "", "The pipsport is put down where the first pip stood, before the swap (%s)" % str(item))
	_still(two, 10)
	if two.can_pass(): two.pass_turn()
	var b := _export(two)
	var checked := _replays(b, a)
	_check(checked.valid and checked.snapshot.players.p0.x == two.snapshot().players.p0.x, "The turn replays to the swap (%s)" % str(checked.get("error", "")))
	# Turn 3: the first pip takes over in the world turn 2 handed off, on the loft.
	var three := _sim(level, b, [a])
	_check(str(three._players.p0.surface_id) == "loft", "The next turn starts with the first pip where the swap put it")
	_wear(three, Catalog.SWAP, 3)
	_check(three.ability_ready(), "At level 3 the first pip may swap again on its next own turn")
	var spent := Abilities.fresh(Catalog.SWAP, 1, {})
	Abilities.spend(spent, 1)
	_check(not Abilities.ready(spent, 3) and not Abilities.ready(spent, 5) and Abilities.ready(spent, 7), "At level 1 it waits until every third own turn")

# --- Throw -------------------------------------------------------------------------

## The screen's ability button (ability_turn.gd request_ability) with empty hands: the locked cue
## and the item hint, no aim, no use queued, so nothing reaches the record; with an item it does not refuse.
func _throw_hint() -> void:
	var sim := _sim(level)
	_wear(sim, Catalog.THROW, 1)
	var stub := GDScript.new()
	stub.source_code = "extends CanvasLayer\nvar hints := []\nfunc hint_item(reduced: bool) -> void: hints.append(reduced)\n"
	stub.reload()
	var sound := GDScript.new()
	sound.source_code = "extends Node\nvar cues := []\nfunc play_fixed_cue(key: String, _variant: int = 0, _lift: int = 0) -> void: cues.append(key)\n"
	sound.reload()
	var app := Preview.new()
	app.sim = sim
	app.running = true
	app.mode = "play"
	app.controls = stub.new()
	app.soundscape = sound.new()
	_check(Catalog.needs_item(Catalog.THROW) and not Catalog.needs_item(Catalog.SLEEP) and not Catalog.needs_item(Catalog.SWAP), "Only Throw needs an item")
	_check(sim.ability_ready() and not sim.holds_item("p0"), "Throw is ready and the hands are empty")
	app.ability_turn.request_ability()
	_check(app.soundscape.cues == ["control_locked"], "An empty press plays the locked cue (%s)" % str(app.soundscape.cues))
	_check(app.controls.hints == [false], "It shows the item hint on the button")
	_check(app.ability_turn.ability_press == null, "It queues no use and starts no aim (the stub has no aim to start)")
	var before := int(sim.tick)
	var state: Dictionary = sim.step({})
	_check(not state.events.any(func(event: String) -> bool: return event.begins_with("ability:") or event.begins_with("item_thrown")), "The press is no use in the rules")
	var kept: Variant = _export(sim).get(Abilities.RECORD_KEY, {})
	_check(kept is Dictionary and str(kept.get("uses", "?")).is_empty() and int(sim.tick) == before + 1, "No throw is recorded (%s)" % str(kept))
	app.settings = {"reduced_motion": true}
	app.ability_turn.request_ability()
	_check(app.controls.hints == [false, true], "Reduce motion reaches the hint")
	var held := _sim(level)
	_wear(held, Catalog.THROW, 1)
	_fetch(held)
	app.sim = held
	_check(held.holds_item("p0") and not app.ability_turn.refused() and app.soundscape.cues.size() == 2, "With an item in hand there is no refusal")
	var button := AbilityButton.new()
	root.add_child(button)
	button.hint_item(false)
	button._set_hint(0.5)
	_check(button.hint == 0.5, "The button's hint plays")
	button.queue_free()
	app.controls.free()
	app.soundscape.free()
	app.free()

func _throw() -> void:
	_throw_hint()
	var empty := _sim(level)
	_wear(empty, Catalog.THROW, 1)
	_check(not _use(empty, [50, 0]), "Holding nothing, a throw takes no use")
	var bare := _sim(level)
	_wear(bare, "")
	_fetch(bare)
	_check(not _use(bare, [50, 0]), "Wearing nothing, nothing is thrown")
	var desk: Dictionary = {}
	for spot: Dictionary in level.item_spots:
		if spot.id == "desk": desk = spot
	# Onto the loft's desk from the dock's edge.
	var sim := _sim(level)
	_wear(sim, Catalog.THROW, 1)
	_fetch(sim)
	_go(sim, [-150, 60])
	var power := 98
	var dir := 2
	var target := Abilities.throw_target(int(sim._players.p0.x), int(sim._players.p0.z), power, dir)
	_check(target.distance_to(Vector2i(int(desk.position_cm[0]), int(desk.position_cm[1]))) < 40, "The aim comes down by the desk (%s)" % str(target))
	var thrown_at := int(sim.tick)
	# Its arc comes down by the desk and it slides into it: the flight the aim draws (throw_path).
	var flying: int = sim.throw_path("p0", power, dir).points.size() - 1
	_check(_use(sim, [power, dir]) and "item_thrown:pipsport" in sim.snapshot().events, "The pipsport is thrown")
	var thrown_events: Array = sim.snapshot().events.duplicate()
	_check(sim.snapshot().players.p0.carrying == "" and not sim.ability_ready(), "It leaves the pip's hands and Throw rests")
	var landed := -1
	var landing: Array = []
	for _step in range(flying + 2):
		var state: Dictionary = sim.step({})
		if "item_landed:pipsport" in state.events:
			landed = int(sim.tick)
			landing = state.events.duplicate()
	# The use's own tick is the arc's first.
	_check(landed - thrown_at == flying and flying >= Abilities.throw_ticks(power) and str(sim._mechanisms.items.pipsport.spot) == "desk", "It flies %d ticks and lands in the desk (%s)" % [flying, str(sim._mechanisms.items.pipsport)])
	_still(sim, 10)
	var record := _export(sim)
	_check(record.get(Abilities.RECORD_KEY) == _json({"code": Abilities.THROW_ARC_CODE, "level": 1, "uses": "%d:%d:%d" % [thrown_at, power, dir]}), "The record keeps the throw's tick, power and aim (%s)" % str(record.get(Abilities.RECORD_KEY)))
	var checked := _replays(record)
	_check(checked.valid and str(checked.snapshot.mechanisms.items.pipsport.spot) == "desk", "The throw replays into the desk (%s)" % str(checked.get("error", "")))
	_check(Catalog.cooldown(Catalog.THROW, 1) == 150 and int(sim._abilities.p0.cool) == 150 * Abilities.TICK_RATE - (int(sim.tick) - thrown_at - 1), "Throw rests 150 s at level 1, counted in world ticks")
	# Short, onto the dock.
	var ground := _sim(level)
	_wear(ground, Catalog.THROW, 2)
	_fetch(ground)
	_go(ground, [-150, 60])
	var from := int(ground._players.p0.x)
	_use(ground, [0, 180])
	_land(ground)
	var rest: Dictionary = ground._mechanisms.items.pipsport
	_check(str(rest.surface_id) == "dock" and int(rest.x) == from - Abilities.THROW_MIN_CM and str(rest.spot).is_empty() and not ground.finished, "Short, it lands on the dock and the turn goes on (%s)" % str(rest))
	# Off the map: lost, and the turn ends with the thrown card.
	var lost := _sim(level)
	_wear(lost, Catalog.THROW, 3)
	_fetch(lost)
	_go(lost, [-150, 60])
	_use(lost, [50, 270])
	var loss: Array = []
	for _step in range(Abilities.throw_ticks(50) + 40):
		if lost.finished: break
		var tick_events: Array = lost.step({}).events
		if "item_lost:pipsport" in tick_events: loss = tick_events.duplicate()
	var shown: Dictionary = lost.snapshot()
	_throw_fx(thrown_events, landing, loss)
	_check(lost.finished and shown.drowned.get("thrown") == "pipsport" and shown.drowned.slot == "p0" and not lost.keeps_draft(), "Thrown off the map, it is lost and the turn ends (%s)" % str(shown.drowned))
	_check(shown.commit_reason == Runtime.THROWN % "pipsport", "The card says the throw lost it")
	var lost_record := _export(lost)
	var replayed := _replays(lost_record)
	_check(replayed.get("snapshot", {}).get("drowned", {}) == shown.drowned, "The lost throw replays to the same loss")
	var math := Abilities.throw_target(0, 0, 100, 90)
	_check(math == Vector2i(0, Abilities.THROW_MAX_CM) and Abilities.throw_target(0, 0, 0, 0) == Vector2i(Abilities.THROW_MIN_CM, 0), "Power 0 to 100 reaches %d to %d cm; 90 degrees is +z" % [Abilities.THROW_MIN_CM, Abilities.THROW_MAX_CM])
	var table := true
	for degrees in range(0, 360):
		table = table and absi(Abilities.sin_milli(degrees) - int(round(sin(deg_to_rad(degrees)) * 1000.0))) <= 1
	_check(table, "The whole-number sine table matches sin to a thousandth")
	_throw_on_crossings()
	_throw_blocked()
	_throw_from_the_well()
	_throw_onto_crossing_ends()
	_throw_round_obstacles()
	_throw_rest_holds()
	_throw_up_onto_the_cliff()
	_throws_land_where_they_come_down()
	_mark_throws_land()
	_throw_aim_screen()
	_throw_cancel()

## A throw that comes down on a crossing rests on it only while it stands open now: the witness
## ferry gated open lands it, shut it is lost, and open water beside it is lost too; First Steps'
## lift, standing at the shore, lands it on the lowered deck (the same live world a walking pip
## reads, so replays agree).
func _throw_on_crossings() -> void:
	var open := level.duplicate(true)
	for stage: Dictionary in open.stages:
		if stage.id == STAGE: stage.gates.append({"route_id": "ferry"})
	for case: Array in [[level, false, "shut ferry"], [open, true, "open ferry"]]:
		var sim := _sim(case[0])
		_wear(sim, Catalog.THROW, 1)
		_hold(sim, [-250, 60])
		_use(sim, [5, 90])
		_land(sim)
		var rest: Dictionary = sim._mechanisms.items.pipsport
		_check(bool(case[1]) == (str(rest.surface_id) == "dock" and int(rest.z) == 160) and bool(case[1]) != sim.finished, "A throw onto the %s %s (%s)" % [case[2], "lands on it" if case[1] else "is lost", str(rest)])
	var water := _sim(level)
	_wear(water, Catalog.THROW, 1)
	_hold(water, [-250, 60])
	_use(water, [60, 90])
	_land(water)
	_check(water.finished and str(water._mechanisms.items.pipsport.holder).is_empty() and water.snapshot().drowned.get("thrown") == "pipsport", "A throw onto open water is lost")
	var steps := FirstSteps.definition()
	var lift := Simulation.new()
	lift.simulation_version = int(steps.simulation_version)
	lift.packed_recordings = true
	lift._reset_trusted(steps, "a-place-to-grow", JourneyCatalog.initial_checkpoint(steps), {}, "a", [])
	_wear(lift, Catalog.THROW, 1)
	lift._players[lift.active_slot].x = -300
	lift._players[lift.active_slot].z = 0
	lift._mechanisms.items.seed = CarriedItems.held(str(lift.active_slot))
	# While the deck is still on its way down, the lowered stop is open air: the marker says lost.
	var platform: Array = lift._platforms[int(lift._stops["lift-low"])]
	var high: Dictionary = (platform[1] as Array).filter(func(each: Dictionary) -> bool: return str(each.id) == "lift-high")[0]
	lift._decks[str(platform[0].id)] = {"from": lift._corner(high), "done": 0, "ticks": 30}
	var on_way: Dictionary = lift.throw_landing(str(lift.active_slot), 50, 0)
	lift._decks.erase(str(platform[0].id))
	var arrived: Dictionary = lift.throw_landing(str(lift.active_slot), 50, 0)
	_check(bool(on_way.lost) and not bool(arrived.lost) and int(arrived.height) == 0, "A lift stop holds a throw only once its deck is there (%s, %s)" % [str(on_way), str(arrived)])
	_use(lift, [50, 0])
	_land(lift)
	var seed_rest: Dictionary = lift._mechanisms.items.seed
	_check(str(seed_rest.surface_id) == "lift-low" and int(seed_rest.height) == 0 and absi(int(seed_rest.x) + 20) <= 2 and int(seed_rest.z) == 0 and not lift.finished, "A throw onto the lowered lift lands on it (%s)" % str(seed_rest))

## A throw meets only what its arc really meets: a tall crate in its way stops the item at the
## crate's foot on the thrower's side (a bonk), a low fern the arc clears does not, and the aim's
## marker (throw_landing) is the very spot the item then rests at, from a high deck down to a
## lower floor too; an item never rests at an island's edge, against its fence.
func _throw_blocked() -> void:
	var dressed := func(kind: String) -> Dictionary:
		var made := level.duplicate(true)
		for stage: Dictionary in made.stages:
			if stage.id == STAGE: stage["scenery"] = Solid.scenery([{"kind": kind, "at": [-300, 0], "surface": "dock", "solid": [[0, 0, 20]]}])
		return made
	for case: Array in [["crate", true], ["fern", false]]:
		var sim := _sim(dressed.call(case[0]))
		_wear(sim, Catalog.THROW, 1)
		_hold(sim, [-380, 0])
		var marker: Dictionary = sim.throw_landing("p0", 40, 0)
		_use(sim, [40, 0])
		var events: Array = sim.snapshot().events.duplicate()
		for _step in range(Abilities.throw_ticks(40) + 40):
			events.append_array(sim.step({}).events)
		var rest: Dictionary = sim._mechanisms.items.pipsport
		var bonked := "item_bonked:pipsport" in events
		_check(bonked == case[1] and not sim.finished, "A %s %s the throw (%s)" % [case[0], "stops" if case[1] else "does not stop", str(rest)])
		_check(str(rest.surface_id) == "dock" and (int(rest.x) >= -345 and int(rest.x) <= -330 if case[1] else absi(int(rest.x) + 140) <= 1) and int(rest.z) == 0, "It rests %s (%s)" % ["in front of the crate, on the thrower's side" if case[1] else "at the aim", str(rest)])
		_check(int(marker.x) == int(rest.x) and int(marker.z) == int(rest.z) and int(marker.height) == int(rest.height) and not bool(marker.lost), "The marker is the landing (%s, %s)" % [str(marker), str(rest)])
	# From the loft (48 cm up) down to the dock: the marker is on the dock's floor, where it lands.
	var deck := _sim(level)
	_wear(deck, Catalog.THROW, 1)
	_hold(deck, [20, 0])
	deck._players.p0.surface_id = "loft"
	deck._players.p0.height = 48
	var down: Dictionary = deck.throw_landing("p0", 50, 180)
	_use(deck, [50, 180])
	_land(deck)
	var low: Dictionary = deck._mechanisms.items.pipsport
	_check(str(low.surface_id) == "dock" and int(low.height) == 0 and int(down.height) == 0 and int(down.x) == int(low.x) and int(down.z) == int(low.z), "Thrown down from the loft, the marker is where it lands on the dock (%s, %s)" % [str(down), str(low)])
	# Aimed at the very edge: it comes to rest clear of the fence line, never on the edge.
	var edge := _sim(level)
	_wear(edge, Catalog.THROW, 1)
	_hold(edge, [-300, 0])
	var near: Dictionary = edge.throw_landing("p0", 5, 180)
	_use(edge, [5, 180])
	_land(edge)
	var fenced: Dictionary = edge._mechanisms.items.pipsport
	_check(int(fenced.x) == -400 + Simulation.THROW_EDGE_CM and int(near.x) == int(fenced.x) and not edge.finished, "Aimed at the edge it rests clear of it (%s)" % str(fenced))

## Puts the live pip at `at` holding the witness pipsport.
func _hold(sim: RefCounted, at: Array) -> void:
	var player: Dictionary = sim._players[sim.active_slot]
	player.x = at[0]
	player.z = at[1]
	sim._mechanisms.items.pipsport = CarriedItems.held(str(sim.active_slot))

## The flight's look (presentation/kit/ability_fx.gd throw_bursts) from the recorded events alone:
## a thrown item starts a capped trail that follows its node, a landing ends it,
## a loss with the shared splash, and an id nothing was thrown for draws nothing.
func _throw_fx(thrown: Array, landing: Array, loss: Array) -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var item := Node3D.new()
	scene.add_child(item)
	var of := func(_id: String) -> Node3D: return item
	for reduced: bool in [false, true]:
		var trails := {}
		var started := Fx.throw_bursts(thrown, trails, of, reduced)
		var flight: RefCounted = trails.get("pipsport")
		_check(started.size() == 1 and flight != null and flight.root.get_child_count() == (Fx.TRAIL_STARS_STILL if reduced else Fx.TRAIL_STARS), "A thrown item starts one capped trail (reduced %s)" % reduced)
		var shown := 0
		for step in range(30):
			item.position = Vector3(0.05 * step, 0.4, 0.0)
			flight.advance(1.0 / 60.0)
			shown = maxi(shown, flight.root.get_children().filter(func(star: Node) -> bool: return (star as Node3D).visible).size())
		_check(shown > 1 and shown <= Fx.TRAIL_STARS and flight.spot().is_equal_approx(item.position), "The trail leaves stars along the arc and follows the item (%d showing)" % shown)
		var puff := Fx.throw_bursts(landing, trails, of, reduced)
		_check(puff.is_empty() and trails.is_empty(), "A landing ends the trail (its dust is the world's, kit/impacts.gd; reduced %s)" % reduced)
		var again := Fx.throw_bursts(thrown, trails, of, reduced)
		var splash := Fx.throw_bursts(loss, trails, of, reduced)
		_check(again.size() == 1 and splash.size() == 1 and splash[0].get_script().resource_path.ends_with("splash_burst.gd") and trails.is_empty(), "A lost item ends it with the shared splash (reduced %s)" % reduced)
		_check(Fx.throw_bursts(landing, trails, of, reduced).is_empty(), "A landing no throw began draws nothing")
		for burst: RefCounted in started + again + puff + splash:
			for _frame in range(200): burst.advance(1.0 / 60.0)
	scene.free()

# --- Lifesaver ---------------------------------------------------------------------

## The witness level with its ferry shut once the pipsport leaves the post box.
func _ferry_level() -> Dictionary:
	var variant := level.duplicate(true)
	for stage: Dictionary in variant.stages:
		if stage.id == STAGE: stage.gates.append({"route_id": "ferry", "when": {"item_id": "pipsport", "spot_id": "post"}})
	return variant

## Turn 2 over a turn 1 that fetches the pipsport late: the second pip stands on
## the ferry when it shuts. Returns the turn 2 simulation, stepped to its end.
func _ferry_fall(definition: Dictionary, a: Dictionary, wear: String) -> RefCounted:
	var two := _sim(definition, a)
	_wear(two, wear, 1)
	_go(two, [-200, 0])
	_check(str(two._players.p1.surface_id) == "dock", "The second pip climbs down to the dock")
	_go(two, [-250, 160])
	_check(str(two._players.p1.surface_id) == "ferry" and two._mechanisms.items.pipsport.spot == "post", "It waits on the ferry before turn 1's replay fetches the pipsport (%s)" % str(two._players.p1))
	for _step in range(int(a.duration_ticks) + 10):
		if two.finished or "lifesaved:p1" in two.snapshot().events: break
		two.step({})
	return two

func _lifesaver() -> void:
	var definition := _ferry_level()
	var one := _sim(definition)
	_wear(one, "")
	_still(one, 300)
	_fetch(one)
	_still(one, 10)
	var a := _export(one)
	var fell := _ferry_fall(definition, a, "")
	_check(fell.finished and str(fell.snapshot().drowned.get("slot", "")) == "p1", "Without a lifesaver the second pip falls with the ferry (%s)" % str(fell.snapshot().drowned))
	var saved := _ferry_fall(definition, a, Catalog.LIFESAVER)
	var state: Dictionary = saved.snapshot()
	_check(not saved.finished and state.drowned.is_empty() and "lifesaved:p1" in state.events, "With one it pops back and the turn goes on")
	_check(str(saved._players.p1.surface_id) == "dock" and int(saved._players.p1.z) <= 120, "On the last ground it stood on (%s)" % str(saved._players.p1))
	_check(not state.events.any(func(event: String) -> bool: return event.begins_with("fell:") or event.begins_with("drowned:")), "Its fall is not shown")
	_check(not saved.ability_ready() and not Abilities.ready(saved._abilities.p1, 4) and Abilities.ready(saved._abilities.p1, 8), "At level 1 it saves once every third own turn")
	# The same turn replayed: its inputs play it again, pop and all.
	_still(saved, 20)
	if saved.can_pass(): saved.pass_turn()
	var b := _export(saved)
	var again := _sim(definition, a)
	for input: Dictionary in proof.expand_recording_inputs(b): again.step(input)
	_check(again.world_hash() == saved.world_hash() and _scene(again) == _scene(saved), "Replayed from its record, the turn ends in the same world")
	_check(Abilities.safe_spot(level, {"x": 0, "z": 0, "surface_id": "ferry"}).is_empty() and not Abilities.safe_spot(level, {"x": 0, "z": 0, "surface_id": "dock"}).is_empty() and Abilities.safe_spot(level, {"x": 0, "z": 0, "surface_id": "dock", "hop": {}}).is_empty(), "Safe ground is an island, never a crossing or a hop")

# --- The record --------------------------------------------------------------------

func _record() -> void:
	var header := Abilities.header({"id": Catalog.THROW, "level": 2}, [[40], [900, 80, 135]])
	_check(header == {"code": Abilities.THROW_ARC_CODE, "level": 2, "uses": "40,900:80:135"}, "The header is the code, the level and the uses as one string")
	var published := Abilities.header({"id": Catalog.THROW, "level": 2, Abilities.FLIGHT: Abilities.PUBLISHED_FLIGHT}, [[40], [900, 80, 135, Abilities.PUBLISHED_FLIGHT]])
	_check(published == {"code": Catalog.code(Catalog.THROW), "level": 2, "uses": "40,900:80:135"}, "A 0.9.0 turn played again records its header as it was (%s)" % str(published))
	_check(Abilities.parse_uses(header.uses) == [[40], [900, 80, 135]] and Abilities.parse_uses("") == [] and Abilities.parse_uses("01") == [] and Abilities.parse_uses("4,") == [] and Abilities.parse_uses("+4") == [], "Uses parse only in their one exact form")
	_check(Abilities.header_error(header, 1000).is_empty() and Abilities.header_error({"code": 1, "level": 1, "uses": ""}, 10).is_empty(), "A good header passes")
	var bad := [
		{"code": 99, "level": 1, "uses": ""}, {"code": 1, "level": 4, "uses": ""}, {"code": 1, "level": 1}, {"code": 1, "level": 1, "uses": "", "x": 1},
		{"code": 3, "level": 1, "uses": "9,9"}, {"code": 3, "level": 1, "uses": "1000"}, {"code": 3, "level": 1, "uses": "5:101:0"}, {"code": 3, "level": 1, "uses": "5:1:360"},
		{"code": 3, "level": 1, "uses": "05"}, {"code": 1.5, "level": 1, "uses": ""}, {"code": 1, "level": 1, "uses": 4},
	]
	_check(bad.all(func(value: Dictionary) -> bool: return Abilities.header_error(value, 1000) == "Invalid ability."), "Unknown codes, bad levels, missing or extra keys, repeated or late ticks, args out of range and other spellings are refused")
	var frames := Abilities.expand_frames({Abilities.RECORD_KEY: header}, range(1000).map(func(_each: Variant) -> Dictionary: return {}))
	_check(frames[0][Abilities.WORN] == {"id": Catalog.THROW, "level": 2} and frames[40][Abilities.USE] == [] and frames[900][Abilities.USE] == [80, 135] and not frames[41].has(Abilities.USE), "The header goes back onto the frames: worn on tick 0, each use on its tick")
	var Primitives: GDScript = load("res://core/physical/recording_primitives.gd")
	_check(Primitives.valid_input({Abilities.WORN: {"id": "sleep", "level": 3}, Abilities.USE: [10, 20]}) and not Primitives.valid_input({Abilities.WORN: {"id": "sleep", "level": 4}}) and not Primitives.valid_input({Abilities.USE: [101, 0]}) and not Primitives.valid_input({Abilities.WORN: {"id": "fly", "level": 1}}), "Inputs carry a worn ability and a use, checked")
	# A turn wearing nothing records no ability key, and its pip keeps nothing on.
	var plain := _sim(level)
	_wear(plain, "")
	_still(plain, 30)
	var plain_record := _export(plain)
	_check(not plain_record.has(Abilities.RECORD_KEY) and plain.ability_view().is_empty() and not plain.snapshot().has("abilities"), "A turn wearing nothing records and shows no ability")
	# A use changed in the record is refused.
	var sim := _sim(level)
	_wear(sim, Catalog.THROW, 1)
	_fetch(sim)
	_go(sim, [-150, 60])
	_use(sim, [98, 2])
	_still(sim, 40)
	var record := _export(sim)
	_check(_replays(record).valid, "The throw turn replays (%s)" % str(_replays(record).get("error", "")))
	var changed: Dictionary = record.duplicate(true)
	changed[Abilities.RECORD_KEY].uses = str(changed[Abilities.RECORD_KEY].uses).replace(":98:", ":40:")
	_check(not _replays(_rehashed(changed)).valid, "A use changed in the record does not replay")
	var malformed: Dictionary = record.duplicate(true)
	malformed[Abilities.RECORD_KEY].level = 9
	_check(_replays(_rehashed(malformed)).get("error", "") == "Invalid ability.", "A malformed ability key is refused")
	# The equip seam (services/ability_equip.gd).
	var Equip: GDScript = load("res://services/ability_equip.gd")
	Equip.use_source(func() -> Variant: return {"id": Catalog.SLEEP, "level": 2.0})
	_check(Equip.equipped() == {"id": Catalog.SLEEP, "level": 2}, "Equipped reads the store's answer")
	Equip.use_source(func() -> Variant: return {"id": "fly", "level": 1})
	_check(Equip.equipped().is_empty(), "An unknown ability is worn as nothing")
	Equip.use_source(func() -> Variant: return {"id": Catalog.SWAP, "level": 7})
	_check(Equip.equipped().is_empty(), "A level out of range is worn as nothing")
	Equip.use_source(Callable())
	_check(Equip.equipped() is Dictionary, "Without a test answer it asks the shop's store")
	# The thrown card (presentation/turn_endings.gd).
	var Endings: GDScript = load("res://presentation/turn_endings.gd")
	var ending: Dictionary = Endings.of({"drowned": {"slot": "p0", "route": "", "tick": 4, "thrown": "pipsport"}, "active_slot": "p0"}, false)
	_check(ending.kind == "thrown" and str(ending.line).contains("lost") and ending.rows == [["try_again"], ["preview", "redo"]], "A lost throw shows its own retry card (%s)" % str(ending))


## Go On Ahead (the-wishing-well@2, stage 1), as the owner's test build showed it: the pip on the
## well floor at the foot of the rope bridge out of the well, holding the handle, throws up and
## back over the well wall and the long stair. The aim's marker (throw_landing) and the landing
## are one calculation (simulation.gd _throw_outcome): over the terrace by the bell it rests on
## the dry cliff top where the marker was; a throw aimed past the terrace's back edge whose
## arc comes down over the terrace lands on it (_throw_plan's floors); only one that clears the
## back edge on its way down is lost, and the marker says so before the tap (drawn on the
## water's face, in the lost look). Across the whole cone and every power, the marker and the
## landing never disagree.
func _throw_from_the_well() -> void:
	var well := WishingWell.definition()
	var at_ladder := func() -> RefCounted:
		var sim := Simulation.new()
		sim.simulation_version = int(well.simulation_version)
		sim.packed_recordings = true
		sim._reset_trusted(well, "go-on-ahead", JourneyCatalog.initial_checkpoint(well), {}, "a", [])
		_wear(sim, Catalog.THROW, 1)
		var slot := str(sim.active_slot)
		var player: Dictionary = sim._players[slot]
		player.x = 1195
		player.z = 8
		player.surface_id = "well-floor"
		player.height = 0
		sim._mechanisms.items.handle = CarriedItems.held(slot)
		# A still tick, so the world (the rope the pip stands in holds the long stair) is the one it aims in.
		sim.step({})
		return sim
	var landed := func(sim: RefCounted, power: int, dir: int) -> Dictionary:
		_use(sim, [power, dir])
		_land(sim)
		return sim._mechanisms.items.handle
	# Toward the lookout bell, 217 degrees from the ladder's foot.
	var terrace: RefCounted = at_ladder.call()
	var marker: Dictionary = terrace.throw_landing(str(terrace.active_slot), 29, 217)
	var rest: Dictionary = landed.call(terrace, 29, 217)
	_check(not bool(marker.lost) and int(marker.height) == WishingWell.CLIFF and Vector3i(int(marker.x), int(marker.height), int(marker.z)) == Vector3i(int(rest.x), int(rest.height), int(rest.z)), "From the well, the marker on the terrace by the bell is where it lands (%s, %s)" % [str(marker), str(rest)])
	_check(str(rest.surface_id) == "cliff" and not terrace.finished, "It rests on the dry terrace and the turn plays on (%s)" % str(rest))
	# Aimed past the terrace's back edge, but coming down over the terrace: it lands on it.
	var over: RefCounted = at_ladder.call()
	var down: Dictionary = over.throw_landing(str(over.active_slot), 75, 217)
	var kept: Dictionary = landed.call(over, 75, 217)
	_check(Abilities.throw_target(1195, 8, 75, 217).y < -208 and not bool(down.lost) and str(kept.surface_id) == "cliff" and int(kept.height) == WishingWell.CLIFF and not over.finished and Vector3i(int(down.x), int(down.height), int(down.z)) == Vector3i(int(kept.x), int(kept.height), int(kept.z)), "Aimed past the terrace but coming down over it, it lands on the terrace where the marker was (%s, %s)" % [str(down), str(kept)])
	# Further still, clearing the terrace's back edge on the way down: the marker says lost before the tap, on the water's face.
	var past: RefCounted = at_ladder.call()
	var lost: Dictionary = past.throw_landing(str(past.active_slot), 80, 255)
	# The aim's flight is that same landing, lost and all (the aim draws it in its lost look).
	var path: Dictionary = past.throw_path(str(past.active_slot), 80, 255)
	var last: Dictionary = path.points.back()
	_check(bool(path.lost) and int(last.height) == 0 and Vector2i(int(last.x), int(last.z)) == Vector2i(int(lost.x), int(lost.z)), "The aim is told the throw is lost, on the water (%s)" % str(last))
	landed.call(past, 80, 255)
	_check(bool(lost.lost) and int(lost.height) == 0 and int(lost.z) < -208, "Past the terrace the marker shows a lost throw on the water (%s)" % str(lost))
	_check(past.finished and past.snapshot().drowned.get("thrown") == "handle", "and only that throw is lost, with the retry card")
	# The whole cone round the bell, every power: the marker and the landing are the same.
	var differ: Array = []
	for dir in range(182, 253, 10):
		for power in range(0, 101, 10):
			var sim: RefCounted = at_ladder.call()
			var shown: Dictionary = sim.throw_landing(str(sim.active_slot), power, dir)
			var item: Dictionary = landed.call(sim, power, dir)
			var dry: bool = not sim.finished and not str(item.surface_id).is_empty()
			var same: bool = bool(shown.lost) != dry and (bool(shown.lost) or Vector3i(int(shown.x), int(shown.height), int(shown.z)) == Vector3i(int(item.x), int(item.height), int(item.z)))
			if not same: differ.append([power, dir, shown, item])
	_check(differ.is_empty(), "From the well the marker is the landing for every power and aim (%s)" % str(differ))

## The owner's Go On Ahead throw (2026-12-14): from the well floor at the foot of the rope
## bridge, the aim swept up over the cliff top and every aim on it read lost: aimed past the
## terrace's back edge, the landing was only ever looked for at the arc's far end, in the sky,
## though the arc comes down onto the terrace 1.6 m above the pip on its way. Now each of those
## lands on the terrace where the marker shows (the left of the cone), and those over the slack,
## shut rope-walk and the sky beyond it still read lost (the right).
func _throw_up_onto_the_cliff() -> void:
	var landed: Array = []
	var lost: Array = []
	var differ: Array = []
	for dir in range(250, 321, 5):
		var sim := _well_at(1180, 10, "well-floor", 0)
		var slot := str(sim.active_slot)
		var shown: Dictionary = sim.throw_landing(slot, 57, dir)
		_use(sim, [57, dir])
		_land(sim)
		var item: Dictionary = sim._mechanisms.items.handle
		(lost if bool(shown.lost) else landed).append(dir)
		if bool(shown.lost) != sim.finished or (not bool(shown.lost) and (str(item.surface_id) != "cliff" or Vector3i(int(shown.x), int(shown.height), int(shown.z)) != Vector3i(int(item.x), int(item.height), int(item.z)))): differ.append([dir, shown, item])
	_check(landed == [250, 255, 260, 265, 270, 275, 280, 285] and differ.is_empty(), "From the well floor, every aim over the cliff top lands on it, as the marker shows (landed %s, lost %s, %s)" % [str(landed), str(lost), str(differ.slice(0, 3))])

## In every stage of every latest chapter that carries items, from the middle of every floor,
## twelve ways and five powers: a throw the marker calls lost never comes down, on its own
## flight (CarriedItems.flying, tick by tick), onto a floor a pip could stand on, so a lost
## throw is one that really falls into the water or off the world.
func _throws_land_where_they_come_down() -> void:
	var wrong: Array = []
	var seen := 0
	for key: String in Registry.keys():
		if Registry.latest_key(key) != key or not Registry.is_journey(key): continue
		var whole := Registry.definition(key)
		if whole.get("items", []).is_empty(): continue
		for stage: Dictionary in whole.get("stages", []):
			var sim := Simulation.new()
			sim.simulation_version = int(whole.simulation_version)
			sim._reset_trusted(whole, str(stage.id), JourneyCatalog.initial_checkpoint(whole), {}, "a", [])
			var here: Dictionary = sim.level
			var floors: Array = here.get("islands", []).map(func(island: Dictionary) -> Dictionary: return {"rect": island.rect_cm, "height": int(island.height_cm)})
			for bridge: Dictionary in here.get("bridges", []):
				if bool(sim._routes.get(str(bridge.id), false)) and not sim._stops.has(str(bridge.id)): floors.append({"rect": bridge.rect_cm, "height": int(bridge.get("height_cm", 0))})
			var slot := str(sim.active_slot)
			for island: Dictionary in here.get("islands", []):
				var rect: Array = island.rect_cm
				(sim._players[slot] as Dictionary).merge({"x": (int(rect[0]) + int(rect[2])) / 2, "z": (int(rect[1]) + int(rect[3])) / 2, "surface_id": str(island.id), "height": int(island.height_cm)}, true)
				for dir in range(0, 360, 30):
					for power in range(0, 101, 25):
						seen += 1
						var shown: Dictionary = sim.throw_landing(slot, power, dir)
						if not bool(shown.lost): continue
						var points: Array = sim.throw_path(slot, power, dir).points
						for tick in range(1, points.size()):
							# Coming down: past the arc's top.
							var at: Dictionary = points[tick]
							if int(at.height) >= int(points[tick - 1].height): continue
							# 2 cm for the flight's whole-tick steps against the plan's whole centimetres.
							var under: Array = floors.filter(func(floor: Dictionary) -> bool: return int(at.height) < int(floor.height) - 2 and Navigation.inside(Vector2i(int(at.x), int(at.z)), floor.rect))
							if not under.is_empty():
								wrong.append("%s %s from %s p%d %d: lost, but comes down on a floor at %s" % [key, str(stage.id), str(island.id), power, dir, str(at)])
								break
	_check(seen > 0 and wrong.is_empty(), "In every latest chapter, no throw the marker calls lost comes down onto a floor first (%d throws; %s)" % [seen, str(wrong.slice(0, 4))])

## Every throw mark in every latest chapter (a stage's "throws"): thrown from the mark's middle
## by its own Throw action, the item lands at the mark's landing spot, never lost.
func _mark_throws_land() -> void:
	var wrong: Array = []
	var seen := 0
	for key: String in Registry.keys():
		if Registry.latest_key(key) != key or not Registry.is_journey(key): continue
		var whole := Registry.definition(key)
		for stage: Dictionary in whole.get("stages", []):
			for thrown: Dictionary in stage.get("throws", []):
				var items: Array = whole.get("items", [])
				if items.is_empty(): continue
				seen += 1
				var sim := Simulation.new()
				sim.simulation_version = int(whole.simulation_version)
				sim._reset_trusted(whole, str(stage.id), JourneyCatalog.initial_checkpoint(whole), {}, "a", [])
				var slot := str(sim.active_slot)
				var mark: Dictionary = thrown.mark
				(sim._players[slot] as Dictionary).merge({"x": int(mark.position_cm[0]), "z": int(mark.position_cm[1]), "surface_id": str(mark.surface_id), "height": int(mark.get("height_cm", 0))}, true)
				var id := str(items[0].id)
				sim._mechanisms.items[id] = CarriedItems.held(slot)
				var took: bool = sim._throw(id, slot)
				for _tick in range(int(thrown.flight_ticks) + 2): sim._advance_flights()
				var spot := CarriedItems.spot(sim.level, str(thrown.to))
				var item: Dictionary = sim._mechanisms.items[id]
				# It rests at the landing spot (loose on its deck, wherever that stands, for one on a platform), or a pip standing there caught it.
				var home: bool = sim._stops.has(str(spot.surface_id)) and sim._stops.get(str(item.surface_id)) == sim._stops[str(spot.surface_id)] or str(item.get("spot", "")) == str(thrown.to) or not str(item.get("holder", "")).is_empty()
				if not took or not home or sim.finished: wrong.append("%s %s %s: %s (to %s)" % [key, str(stage.id), str(thrown.id), str(item), str(spot.get("id", ""))])
	_check(seen > 0 and wrong.is_empty(), "Every throw mark in every latest chapter lands its item at its landing spot (%d marks; %s)" % [seen, str(wrong)])

## Go On Ahead with the live pip, holding the handle, put at (`x`, `z`) on `surface` at
## `height`, after one still tick; `other` puts the friend's pip there too ([x, z]).
func _well_at(x: int, z: int, surface: String, height: int, other: Array = []) -> RefCounted:
	var well := WishingWell.definition()
	var sim := Simulation.new()
	sim.simulation_version = int(well.simulation_version)
	sim.packed_recordings = true
	sim._reset_trusted(well, "go-on-ahead", JourneyCatalog.initial_checkpoint(well), {}, "a", [])
	_wear(sim, Catalog.THROW, 1)
	var slot := str(sim.active_slot)
	var player: Dictionary = sim._players[slot]
	player.merge({"x": x, "z": z, "surface_id": surface, "height": height}, true)
	if not other.is_empty(): (sim._players["p1" if slot == "p0" else "p0"] as Dictionary).merge({"x": int(other[0]), "z": int(other[1])}, true)
	sim._mechanisms.items.handle = CarriedItems.held(slot)
	sim.step({})
	return sim

## A throw that comes down on a crossing rests at its nearer end, tagged with that end's
## own floor at that floor's height (CarriedItems.dropped_at), so it is drawn where it
## lies and a pip there picks it up. The owner's Go On Ahead throw from the foot of the
## rope bridge out of the well came down on the bridge's tower end tagged as the well
## floor: drawn 1.6 m down in the gap under the bridge, and nobody could pick it up.
## From each crossing's foot, every aim and power: each dry landing lies on a floor at
## that floor's height, and is the marker.
func _throw_onto_crossing_ends() -> void:
	var ladder := _well_at(1190, 16, "well-floor", 0)
	var marker: Dictionary = ladder.throw_landing(str(ladder.active_slot), 70, 0)
	_use(ladder, [70, 0])
	_land(ladder)
	var rest: Dictionary = ladder._mechanisms.items.handle
	var taker := {"surface_id": "tower", "x": int(rest.x) + 20, "z": int(rest.z), "height": WishingWell.CLIFF}
	_check(str(rest.surface_id) == "tower" and int(rest.height) == WishingWell.CLIFF and int(rest.x) == 1664 and not ladder.finished, "Thrown up the rope bridge out of the well, it rests at the tower end, on the tower (%s)" % str(rest))
	_check(CarriedItems.can_pick(taker, rest, ladder.level) and Vector3i(int(marker.x), int(marker.height), int(marker.z)) == Vector3i(int(rest.x), int(rest.height), int(rest.z)), "where the marker was, and a pip on the tower picks it up (%s)" % str(marker))
	var floors: Dictionary = {}
	for island: Dictionary in ladder.level.islands: floors[str(island.id)] = island
	var wrong: Array = []
	for foot: Array in [[1190, 16, "well-floor", 0], [1032, 170, "garden-east", 0], [-496, 170, "garden", 0], [-496, -40, "cliff", WishingWell.CLIFF]]:
		for dir in range(0, 360, 30):
			for power in range(0, 101, 25):
				var sim := _well_at(int(foot[0]), int(foot[1]), str(foot[2]), int(foot[3]), [-320, 190])
				var shown: Dictionary = sim.throw_landing(str(sim.active_slot), power, dir)
				_use(sim, [power, dir])
				_land(sim)
				var item: Dictionary = sim._mechanisms.items.handle
				if bool(shown.lost):
					if not sim.finished: wrong.append([foot, power, dir, "lost marker, kept", item])
					continue
				var under: Dictionary = floors.get(str(item.surface_id), {})
				var lies: bool = not under.is_empty() and int(under.height_cm) == int(item.height) and Navigation.inside(Vector2i(int(item.x), int(item.z)), under.rect_cm)
				if not lies or Vector3i(int(shown.x), int(shown.height), int(shown.z)) != Vector3i(int(item.x), int(item.height), int(item.z)): wrong.append([foot, power, dir, shown, item])
	_check(wrong.is_empty(), "From every crossing's foot, each landing lies on its floor at its height, as the marker shows (%s)" % str(wrong.slice(0, 4)))
	_drop_on_every_crossing_end()

## An item dropped on a crossing (a throw, or Swap going off, from = "") rests on the floor
## that touches the end it lies at, whichever way the crossing runs (route_ends puts the
## lower x or z first, so a crossing that starts on its higher end is reversed): in every
## stage of every latest chapter, at each end that a floor it joins touches, the item is on
## that floor and a pip there picks it up. (A platform or swing span resting off its floors
## has no touching floor at that end, and is left out.)
func _drop_on_every_crossing_end() -> void:
	var wrong: Array = []
	var seen := 0
	for key: String in Registry.keys():
		if Registry.latest_key(key) != key or not Registry.is_journey(key): continue
		var whole := Registry.definition(key)
		var stage_levels: Array = whole.get("stages", []).map(func(stage: Dictionary) -> Dictionary: return JourneyCatalog.stage_definition(whole, str(stage.id)))
		if stage_levels.is_empty(): stage_levels = [whole]
		for level: Dictionary in stage_levels:
			var floors: Dictionary = {}
			for island: Dictionary in level.get("islands", []): floors[str(island.id)] = island
			for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
				var ends := CarriedItems.route_ends(route)
				for index in range(2):
					var end: Dictionary = ends[index]
					var touching: Array = []
					for id: String in [str(route.get("from_surface", "")), str(route.get("to_surface", ""))]:
						if floors.has(id) and not touching.has(id) and CarriedItems.gap(floors[id].rect_cm, end) <= 1.0: touching.append(id)
					if touching.is_empty(): continue
					seen += 1
					var rest := CarriedItems.dropped_at(level, str(route.id), {"x": end.x, "z": end.z, "height": end.height, "surface_id": ""}, "")
					var taker := {"surface_id": str(rest.surface_id), "x": int(rest.x), "z": int(rest.z), "height": int(rest.height)}
					if not touching.has(str(rest.surface_id)) or not CarriedItems.can_pick(taker, rest, level): wrong.append("%s %s %s end %d -> %s (touching %s)" % [key, str(level.get("stage_id", "")), str(route.id), index, str(rest.surface_id), str(touching)])
	_check(seen > 0 and wrong.is_empty(), "Dropped on either end of every crossing in every latest chapter, an item lies on the floor that touches that end and can be picked up (%d ends; %s)" % [seen, str(wrong.slice(0, 6))])

## A throw never rests inside a level obstacle (the rocks and the rope drum pips walk
## round) nor hangs over an open hole: at the rope drum and the standing stone it settles
## short of them on the line back, within a pip's reach; on the well's mouth it falls
## through to the well floor, as a pip would. The marker shows each of them.
func _throw_round_obstacles() -> void:
	for case: Array in [[2048, 0, "tower", 14, 270, "rope-drum-1"], [736, -40, "cliff", 8, 270, "standing-stone-4"]]:
		var sim := _well_at(int(case[0]), int(case[1]), str(case[2]), WishingWell.CLIFF)
		var shown: Dictionary = sim.throw_landing(str(sim.active_slot), int(case[3]), int(case[4]))
		_use(sim, [int(case[3]), int(case[4])])
		_land(sim)
		var item: Dictionary = sim._mechanisms.items.handle
		var block: Array = sim.level.obstacles.filter(func(each: Dictionary) -> bool: return str(each.id) == str(case[5]))[0].rect_cm
		var at := Vector2i(int(item.x), int(item.z))
		var near := Vector2i(clampi(at.x, int(block[0]), int(block[2])), clampi(at.y, int(block[1]), int(block[3])))
		_check(str(item.surface_id) == str(case[2]) and not Navigation.inside(at, block) and at.distance_to(near) <= CarriedItems.PICK_REACH_CM and Vector2i(int(shown.x), int(shown.z)) == at, "Thrown at the %s, it rests beside it within reach, where the marker was (%s, %s)" % [str(case[5]), str(item), str(shown)])
	var mouth := _well_at(1160, -150, "cliff", WishingWell.CLIFF)
	var marker: Dictionary = mouth.throw_landing(str(mouth.active_slot), 10, 90)
	_use(mouth, [10, 90])
	_land(mouth)
	var fell: Dictionary = mouth._mechanisms.items.handle
	_check(str(fell.surface_id) == "well-floor" and int(fell.height) == 0 and int(marker.height) == 0 and not bool(marker.lost) and not mouth.finished, "Thrown onto the well's mouth, it falls through to the well floor, as the marker shows (%s, %s)" % [str(fell), str(marker)])

## Where a throw rests is fixed as it is thrown, so the arc and the marker are where it
## lands: aimed at the cliff steps' foot while the friend holds the crank, it still lands
## there when the friend lets go mid-flight (the steps' end is on the lawn); never lost.
func _throw_rest_holds() -> void:
	var sim := _well_at(-496, 200, "garden", 0, [-320, 190])
	var slot := str(sim.active_slot)
	var other := "p1" if slot == "p0" else "p0"
	_check(bool(sim._routes.get("cliff-steps", false)), "The friend on the crank holds the cliff steps open")
	var shown: Dictionary = sim.throw_landing(slot, 0, 270)
	_use(sim, [0, 270])
	(sim._players[other] as Dictionary).merge({"x": -200, "z": 250}, true)
	_land(sim)
	var item: Dictionary = sim._mechanisms.items.handle
	_check(not bool(sim._routes.get("cliff-steps", false)) and not sim.finished and not bool(shown.lost) and Vector3i(int(shown.x), int(shown.height), int(shown.z)) == Vector3i(int(item.x), int(item.height), int(item.z)) and str(item.surface_id) == "garden", "Let go mid-flight, it lands where the marker was, at the steps' foot on the lawn (%s, %s)" % [str(shown), str(item)])

## A Throw's aim backed out of (a use with no numbers): the item stays held, the rest is a
## throw's, a second use inside it is refused, and the record replays to the same world.
func _throw_cancel() -> void:
	var thrown := _sim(level)
	_wear(thrown, Catalog.THROW, 2)
	_fetch(thrown)
	var cancelled := _sim(level)
	_wear(cancelled, Catalog.THROW, 2)
	_fetch(cancelled)
	_check(_use(thrown, [50, 0]) and _use(cancelled, []), "A throw and a cancel are both taken")
	_check(cancelled.snapshot().players.p0.carrying == "pipsport" and not cancelled._flights.has("pipsport") and "ability:throw_cancel:p0" in cancelled.snapshot().events, "The cancel keeps the item in hand and flies nothing")
	_check(int(cancelled._abilities.p0.cool) == int(thrown._abilities.p0.cool) and int(cancelled._abilities.p0.cool) > 0 and not cancelled.ability_ready(), "Its rest is the throw's (%d ticks)" % int(cancelled._abilities.p0.cool))
	_check(not _use(cancelled, [50, 0]) and not _use(cancelled, []), "A second use inside the rest is refused, thrown or cancelled")
	var record := _export(cancelled)
	_check(str(record.ability.uses).is_valid_int() and Abilities.header_error(record.ability, int(record.duration_ticks)).is_empty(), "The use is recorded as its tick alone (%s)" % str(record.ability.uses))
	_still(cancelled, 5)
	var replayed := _replays(_export(cancelled))
	_check(replayed.get("snapshot", {}).get("players", {}) == cancelled.snapshot().players, "A recording with a cancel replays to the same pips and item")
	var screen := _sim(level)
	_wear(screen, Catalog.THROW, 1)
	_fetch(screen)
	var app := Preview.new()
	app.sim = screen
	app.running = true
	app.mode = "play"
	var stub := GDScript.new()
	stub.source_code = "extends CanvasLayer\nvar throw_aim: Control\n"
	stub.reload()
	app.controls = stub.new()
	var aim := ThrowAim.new()
	var world := Node3D.new()
	var camera := Camera3D.new()
	var pip := Node3D.new()
	for node: Node in [world, camera, pip, aim]: root.add_child(node)
	app.controls.throw_aim = aim
	aim.cancelled.connect(app.ability_turn.throw_cancelled)
	for phase: String in ["power", "aim"]:
		app.ability_turn.ability_press = null
		aim.start(world, camera, pip, 0)
		aim._phase = phase
		aim.cancel()
		_check(not aim.aiming() and aim.wind().is_empty() and app.ability_turn.ability_press == [], "Cancelled in the %s stage the aim closes and queues the bare use" % phase)
	_check(app.ability_turn.ability_press == [] and _use(screen, app.ability_turn.ability_press) and screen.snapshot().players.p0.carrying == "pipsport", "The queued cancel is taken and the pip still holds the item")
	for node: Node in [world, camera, pip, aim]: node.free()
	app.controls.free()
	app.free()

## The screen while a throw is aimed (relay_preview.gd): the action button (Put down) and Finish
## are greyed through their shared state and Put down's press does nothing, for the whole aim; its release queues the throw, after which the button comes back.
func _throw_aim_screen() -> void:
	var sim := _sim(level)
	_wear(sim, Catalog.THROW, 1)
	_fetch(sim)
	var stub := GDScript.new()
	stub.source_code = "extends CanvasLayer\nvar throw_aim: Control\n"
	stub.reload()
	var app := Preview.new()
	app.sim = sim
	app.running = true
	app.mode = "play"
	app.controls = stub.new()
	var aim := ThrowAim.new()
	var world := Node3D.new()
	var camera := Camera3D.new()
	var pip := Node3D.new()
	for node: Node in [world, camera, pip, aim]: root.add_child(node)
	app.controls.throw_aim = aim
	aim.aimed.connect(app.ability_turn.throw_aimed)
	var shown := {"context_action": {"label": "Put down", "enabled": true}, "can_end_early": true}
	_check(sim.context_action().get("enabled", false) and app.ability_turn.hold_action_while_aiming(shown).context_action.enabled, "Holding the item, Put down is live before the aim")
	aim.start(world, camera, pip, 0)
	var held: Dictionary = app.ability_turn.hold_action_while_aiming(shown)
	_check(not held.context_action.enabled and not held.can_end_early and shown.context_action.enabled, "While aiming Put down and Finish are greyed (the shared state, the snapshot untouched)")
	app._request_action()
	_check(not app.action_pressed, "and its press does nothing")
	aim._clock = 0.55
	aim._process(0.0)
	var power: int = aim._power
	aim.release()
	_check(not aim.aiming() and app.ability_turn.ability_press == [power, 0], "Its release throws along the aim as it stands (%s)" % str(app.ability_turn.ability_press))
	_check(app.ability_turn.hold_action_while_aiming(shown).context_action.enabled and app.ability_turn.hold_action_while_aiming(shown).can_end_early, "Put down and Finish come back once it is thrown")
	app._request_action()
	_check(app.action_pressed, "and presses again")
	for node: Node in [world, camera, pip, aim]: node.free()
	app.controls.free()
	app.free()
