extends "res://tests/ability_witness.gd"
## The rules of the Squirter, the Fishing rod and the Yo-yo (core/physical/abilities.gd,
## runtime.gd _advance_abilities and _yoyo_saves), on the carried items witness level:
## - squirter: aimed and cancelled as a throw is, it soaks the other pip where the water
##   lands and changes nothing else on any tick;
## - fishing rod: it casts only from an island's edge with empty hands, and the friend's
##   replay reels up the same thing;
## - yo-yo: a dropped or floated item comes back once, its pip where it was before and never
##   further on, and the friend's item, a thrown one and a fall stay lost;
## - each record replays, plays on over a hand-off and names why a tap is turned down.

const OTHER := {"p0": "p1", "p1": "p0"}

func _suite() -> String:
	return "backitems"

func _backitems() -> void:
	_catalog_rows()
	_squirter()
	_squirter_changes_nothing()
	_rod()
	_yoyo_drop()
	_yoyo_float()
	_yoyo_limits()
	_refusals()

const RoomsApi = preload("res://services/rooms_api.gd")

func _catalog_rows() -> void:
	_check([Catalog.code("squirter"), Catalog.code("fishingrod"), Catalog.code("yoyo")] == [6, 7, 8], "Their codes are 6, 7 and 8, never Throw's second one")
	for id: String in ["squirter", "fishingrod"]:
		_check(Catalog.rarity(id) == "common" and [1, 2, 3].map(func(at: int) -> int: return Catalog.cooldown(id, at)) == [60, 45, 30] and Catalog.cooldown_unit(id) == Catalog.UNIT_SECONDS, "%s is common and rests 60, 45 and 30 s" % id)
	_check(Catalog.rarity("yoyo") == "epic" and [1, 2, 3].map(func(at: int) -> int: return Catalog.cooldown("yoyo", at)) == [3, 2, 1] and Catalog.cooldown_unit("yoyo") == Catalog.UNIT_TURNS, "The yo-yo is epic and ready every 3rd, 2nd and every turn")
	_check(Catalog.BACK_ITEMS_READY or (Catalog.for_sale() == ["sleep", "swap", "throw", "lifesaver"] and not RoomsApi.capability_headers(HTTPClient.METHOD_GET, "/v2/capabilities").has(RoomsApi.ABILITY_SET_HEADER)), "Until the models land no shop shows them and the app does not say it reads them")
	# The same numbers as backend/test/fishing.test.ts.
	_check([Abilities.catch_of("0a1b2c" + "0".repeat(58), "p0", 0), Abilities.catch_of("0a1b2c" + "0".repeat(58), "p1", 41), Abilities.catch_of("ffffff" + "0".repeat(58), "p0", 900)] == [4, 0, 3], "A catch is one whole number sum of the record (%s)" % str([Abilities.catch_of("0a1b2c" + "0".repeat(58), "p0", 0), Abilities.catch_of("0a1b2c" + "0".repeat(58), "p1", 41), Abilities.catch_of("ffffff" + "0".repeat(58), "p0", 900)]))

## Every event of `record`'s turn played again over `prior`, by tick.
func _played(record: Dictionary, prior: Dictionary = {}) -> Dictionary:
	var sim := _sim(level, prior)
	var seen := {}
	for input: Dictionary in proof.expand_recording_inputs(record):
		var state: Dictionary = sim.step(input)
		if not state.events.is_empty(): seen[int(sim.tick)] = state.events.duplicate()
	return seen

func _steps(sim: RefCounted, count: int, seen: Dictionary) -> void:
	for _step in range(count):
		var state: Dictionary = sim.step({})
		if not state.events.is_empty(): seen[int(sim.tick)] = state.events.duplicate()

func _has(seen: Dictionary, prefix: String) -> bool:
	return seen.values().any(func(events: Array) -> bool: return events.any(func(event: String) -> bool: return event.begins_with(prefix)))

## The second pip climbs down to the dock and squirts the first.
func _squirter() -> void:
	var one := _sim(level)
	_wear(one, "")
	_still(one, 20)
	var a := _export(one)
	var two := _sim(level, a)
	_wear(two, Catalog.SQUIRTER, 1)
	_go(two, [-150, 0])
	var power := int(ceil((150.0 - Abilities.THROW_MIN_CM) * 100.0 / (Abilities.THROW_MAX_CM - Abilities.THROW_MIN_CM)))
	var path: Dictionary = two.squirt_path("p1", power, 180)
	var before := _scene(two)
	_check(_use(two, [power, 180]) and two.ability_view().p1.has("shot"), "The second pip squirts at the first")
	var seen := {}
	_steps(two, path.points.size(), seen)
	_check(_has(seen, "splashed:p1:") and _has(seen, "soaked:p0") and not two.ability_view().p1.has("shot"), "The water lands on the first pip and is gone (%s)" % str(seen))
	_check(_scene(two) == before, "Nobody moved and nothing else changed")
	_check(int(two._abilities.p1.cool) > 0 and not _use(two, [power, 180]), "It rests")
	two.pass_turn()
	var b := _export(two)
	_check(b.ability.code == 6 and Abilities.parse_uses(b.ability.uses).size() == 1 and _replays(b, a).valid, "The turn records its squirt and replays (%s)" % str(_replays(b, a).get("error", "")))
	var again := _played(b, a)
	_check(seen.keys().all(func(at: int) -> bool: return again.get(at) == seen[at]), "Every splash plays back on its own tick")
	# A cancelled aim: nothing flies and the whole rest is spent.
	var cancelled := _sim(level)
	_wear(cancelled, Catalog.SQUIRTER, 2)
	_check(_use(cancelled, []) and "ability:squirter_cancel:p0" in cancelled.snapshot().events and not cancelled.ability_view().p0.has("shot") and int(cancelled._abilities.p0.cool) == 45 * Abilities.TICK_RATE, "A cancelled aim squirts nothing and costs the full rest")

## The same turn with and without squirts has the same pips, pieces, items and routes on every tick.
func _squirter_changes_nothing() -> void:
	var plain := _sim(level)
	var wet := _sim(level)
	_wear(plain, "")
	_wear(wet, Catalog.SQUIRTER, 3)
	var same := true
	for step in range(1100):
		var input := {"move_x": [0.0, 1.0, -1.0, 0.0][(step / 40) % 4], "interact": step % 97 == 0}
		plain.step(input.duplicate())
		if step % 40 == 1: input[Abilities.USE] = [(step * 13) % 101, (step * 37) % 360]
		wet.step(input)
		same = same and _scene(plain) == _scene(wet) and _digest(plain) == _digest(wet)
	_check(same and wet._ability_uses.size() == 2, "Squirting changes no pip, piece, item or route on any tick (%d squirts)" % wet._ability_uses.size())

func _digest(sim: RefCounted) -> String:
	var world: Dictionary = sim.save_world()
	world.erase("abilities")
	return Runtime.Canonical.digest(world)

func _rod() -> void:
	var one := _sim(level)
	_wear(one, Catalog.FISHING_ROD, 1)
	_check(one._ability_cast("p0") != {} and one.ability_refusal() == &"", "The first pip stands near enough to the dock's edge")
	_still(one, 10)
	_check(_use(one) and one.ability_view().p0.has("cast"), "It casts")
	var used := int(one.tick) - 1
	var seen := {}
	_steps(one, 20, seen)
	var a := _export(one)
	_steps(one, Abilities.REEL_TICKS, seen)
	var caught := "caught:p0:%d" % Abilities.catch_of(str(start.checkpoint_hash), "p0", used)
	_check(seen.get(used + Abilities.REEL_TICKS, []) == [caught, "hurrah:p0"], "The catch and the hurrah come together when the line is in (%s)" % str(seen))
	_check(_replays(_export(one)).valid and _played(_export(one)).get(used + Abilities.REEL_TICKS) == [caught, "hurrah:p0"], "Played back it is the same catch on the same tick")
	# A turn that ends on the very tick the line is in has its catch, and the server pays the same tick (backend/test/fishing.test.ts).
	var last := _sim(level)
	_wear(last, Catalog.FISHING_ROD, 1)
	var cast_at := int(last.tick)
	var ending := {}
	_check(_use(last), "It casts again")
	_steps(last, Abilities.REEL_TICKS - 1, ending)
	var short := _export(last)
	_check(_has(ending, "caught:p0:") and int(short.duration_ticks) == cast_at + Abilities.REEL_TICKS, "Caught on the turn's last tick, %d ticks after the cast (%s)" % [Abilities.REEL_TICKS, str(short.duration_ticks)])
	# Ended mid reel, the line comes in beside the next turn, with the same catch.
	var two := _sim(level, a)
	_wear(two, "")
	var after := {}
	_steps(two, 60 + Abilities.REEL_TICKS, after)
	_check(after.values().any(func(events: Array) -> bool: return caught in events), "Over the hand-off the friend's line brings up the same thing (%s)" % str(after))
	# Turned down: hands full, no edge in reach, off an island.
	var full := _sim(level)
	_wear(full, Catalog.FISHING_ROD, 1)
	_fetch(full)
	_check(full.ability_refusal() == Abilities.HANDS_FULL and not _use(full) and full._ability_uses.is_empty() and int(full._abilities.p0.cool) == 0, "Full hands cast nothing, rest nothing and record nothing")
	var wide := level.duplicate(true)
	wide.islands[0].rect_cm = [-700, -400, -100, 118]
	wide.starts.p0.position_cm = [-400, -140]
	var inland := _sim(wide)
	_wear(inland, Catalog.FISHING_ROD, 1)
	_check(inland.ability_refusal() == Abilities.NO_EDGE and not _use(inland), "Away from every edge it says so and casts nothing")

## The first pip walks the pipsport onto the ladder.
func _onto_ladder(wear: String, at_level: int = 1) -> RefCounted:
	var sim := _sim(level)
	_wear(sim, wear, at_level)
	_fetch(sim)
	_go(sim, [-130, 0])
	for _step in range(60):
		if sim.finished or "yoyoed:p0" in sim.snapshot().events: break
		sim.step({"move_x": 1.0})
	return sim

func _yoyo_drop() -> void:
	var lost := _onto_ladder("")
	_check(lost.finished and str(lost._drowned.get("dropped", "")) == "pipsport", "Without a yo-yo the item is dropped at the ladder and the turn ends")
	var sim := _onto_ladder(Catalog.YOYO)
	var state: Dictionary = sim.snapshot()
	_check(not sim.finished and state.drowned.is_empty() and "yoyoed:p0" in state.events and not state.events.has("dropped:p0"), "With one the turn goes on (%s)" % str(state.events))
	_check(state.players.p0.carrying == "pipsport" and state.players.p0.surface_id == "dock", "The pip is back on the dock with the item in its hands (%s)" % str(state.players.p0))
	var held_at := Vector2i(int(sim._players.p0.x), int(sim._players.p0.z))
	for _step in range(30): sim.step({"move_x": 1.0})
	_check(not sim.finished and held_at == Vector2i(int(sim._players.p0.x), int(sim._players.p0.z)), "A stick still pushed at the ladder does not walk it straight back on")
	sim.step({"move_z": 1.0})
	_check(int(sim._players.p0.z) > held_at.y, "Turned away it walks at once")
	_still(sim, 5)
	var record := _export(sim)
	_check(str(record.ability.uses).is_empty() and _replays(record).valid, "It records no use and replays (%s)" % str(_replays(record).get("error", "")))
	var next := _sim(level, record)
	_wear(next, "")
	_until(next, int(record.duration_ticks))
	_check(next.save_world().players.p0 == sim.save_world().players.p0 and next._mechanisms.items == sim._mechanisms.items, "The friend's replay ends with the same pip and item")
	for _step in range(60): sim.step({"move_x": 1.0} if absi(int(sim._players.p0.z)) < 20 else {"move_z": -0.5})
	_check(sim.finished and str(sim._drowned.get("dropped", "")) == "pipsport", "Resting, it saves nothing a second time")
	_check(not Abilities.ready(sim._abilities.p0, 5) and Abilities.ready(sim._abilities.p0, 7), "At level 1 it is ready every third own turn")

## A dock spot whose current loses what is put in it.
func _chute_level() -> Dictionary:
	var variant := level.duplicate(true)
	variant.item_spots.append({"id": "chute", "surface_id": "dock", "position_cm": [-150, -80], "height_cm": 0})
	for stage: Dictionary in variant.stages:
		if stage.id != STAGE: continue
		stage.controls = variant.stages[1].controls.duplicate(true)
		stage.current_legs = [{"from": "chute", "to": "eddy", "control_id": "current", "value": "south", "loses": true}]
	return variant

func _yoyo_float() -> void:
	var definition := _chute_level()
	for wear: String in ["", Catalog.YOYO]:
		var sim := _sim(definition)
		_wear(sim, wear)
		_fetch(sim)
		_go(sim, [-150, -60])
		_tap(sim)
		if wear.is_empty():
			_check(sim.finished and str(sim._drowned.get("floated", "")) == "pipsport", "Put in the current, the item is lost and the turn ends")
			continue
		var item: Dictionary = sim._mechanisms.items.pipsport
		_check(not sim.finished and "yoyoed:p0" in sim.snapshot().events and str(item.surface_id) == "dock" and str(item.spot).is_empty() and str(item.holder).is_empty(), "With a yo-yo it comes back to the dock (%s)" % str(item))
		_check(Vector2i(int(item.x), int(item.z)) == Vector2i(int(sim._players.p0.x), int(sim._players.p0.z)), "Where its pip last stood holding it")
		_tap(sim)
		_check(sim.snapshot().players.p0.carrying == "pipsport", "The pip can pick it up again")
		_check(_replays_on(definition, sim), "The turn plays back to the same world")

func _replays_on(definition: Dictionary, sim: RefCounted) -> bool:
	var again := _sim(definition)
	for input: Dictionary in proof.expand_recording_inputs(_export(sim)): again.step(input)
	return again.world_hash() == sim.world_hash()

## What a yo-yo never saves.
func _yoyo_limits() -> void:
	var definition := _ferry_level()
	var one := _sim(definition)
	_wear(one, "")
	_still(one, 300)
	_fetch(one)
	_still(one, 10)
	var fell := _ferry_fall(definition, _export(one), Catalog.YOYO)
	_check(fell.finished and str(fell._drowned.get("slot", "")) == "p1", "A yo-yo never saves a falling pip")
	var sim := _sim(level)
	_wear(sim, Catalog.YOYO)
	_fetch(sim)
	_still(sim, 1)
	sim._drowned = {"slot": "p0", "route": "", "tick": 1, "thrown": "pipsport"}
	_check(not sim._yoyo_saves(), "Nor an item lost in a throw")
	# The item once in the friend's hands is the friend's.
	sim._drowned = {}
	sim._item_back("pipsport", "p1", {})
	_still(sim, 1)
	sim._drowned = {"slot": "p0", "route": "eddy", "tick": 1, "floated": "pipsport"}
	_check(sim._abilities.p0.item.is_empty() and not sim._yoyo_saves(), "Nor an item the friend held last")
	# Swapped onto a crossing, it forgets the island it came from.
	var swapped := _ferry_level()
	var two := _sim(swapped)
	_wear(two, Catalog.YOYO)
	two._players.p1 = {"x": -250, "z": 160, "height": 0, "surface_id": "ferry"}
	two._abilities.p1 = Abilities.fresh(Catalog.SWAP, 1, two._players.p1)
	two._abilities.p1.armed = true
	two._fire_swap()
	_check(two._abilities.p0.safe.is_empty(), "After a swap it has no way back to where it stood before")

func _refusals() -> void:
	var sim := _sim(level)
	_wear(sim, Catalog.THROW)
	_check(sim.ability_refusal() == Abilities.HANDS_EMPTY, "A throw with empty hands says so")
	for id: String in [Catalog.YOYO, Catalog.LIFESAVER]:
		sim = _sim(level)
		_wear(sim, id)
		_check(sim.ability_refusal() == Abilities.AUTOMATIC and not _use(sim), "%s works by itself and takes no tap" % id)
	sim = _sim(level)
	_wear(sim, Catalog.SWAP)
	_use(sim)
	_check(sim.ability_refusal() == Abilities.ARMED, "An armed swap says it is set")
	for id: String in [Catalog.SLEEP, Catalog.SQUIRTER, Catalog.FISHING_ROD]:
		sim = _sim(level)
		_wear(sim, id)
		_check(sim.ability_refusal() == &"" and _use(sim, [50, 0] if id == Catalog.SQUIRTER else []) and sim.ability_refusal() == Abilities.RESTING, "%s used says it is resting" % id)
