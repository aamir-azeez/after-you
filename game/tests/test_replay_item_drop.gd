extends SceneTree
## A carrier that is away takes nothing (core/journey/simulation.gd
## _carriers_away, core/physical/carried_items.gd lay): the live world wins over
## what the friend's recording did, for items as for a replayed pip's footing.
## On the witness level (tests/carried_items_level.gd) with a bucket lift: its
## leg from the dock's post box up to the loft's desk is wound while someone
## stands on the loft's winch board, so while it goes the bucket is away.
## - turn 1: p0 carries the pipsport to the post box and puts it in the bucket
##   (nobody winds), so the recording has it in the bucket;
## - turn 2: the live pip stands on the winch board before the replay's put, so
##   the replay's put finds no bucket: the pipsport rests on the dock at the
##   replay's feet on every tick after, never at the desk; let go, the bucket
##   comes back empty; the turn plays again to the same record;
## - turn 2 with the winch wound only after the put: the bucket carries it up,
##   reaching the desk on the very tick its travel does;
## - the live pip putting it in while the other pip winds rests it the same way;
## - the bucket travels over ticks (simulation.gd _hoists): an item put in while
##   it comes back down rests on the dock; put in once it is back at the start
##   and wound, it rides up out of reach and arrives with it; the world's
##   bucket (kit/pieces/current.gd) stands where the sim has it on every tick.
const Simulation = preload("res://core/journey/simulation.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Level = preload("res://tests/carried_items_level.gd")
const CurrentKit = preload("res://presentation/kit/pieces/current.gd")
const POST := [-350, 70]
const WINCH := [100, 80]
const OFF_WINCH := [250, 0]
var checks := 0
var failures := 0
var level: Dictionary
var start: Dictionary

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	level = _bucket_level()
	start = Level.initial_checkpoint(level)
	_check(CarriedItems.problems(level).is_empty(), "The bucket witness is sound: %s" % [CarriedItems.problems(level)])
	var a := _turn_one()
	if not a.is_empty():
		_away_bucket(a)
		_bucket_down(a)
	_live_put()
	_travel()
	print("REPLAY ITEM DROP: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Stage 1 with p0 carrying the pipsport, a winch board on the loft and a
## bucket leg from the post box up to the desk.
func _bucket_level() -> Dictionary:
	var bucket := Level.definition()
	var stage: Dictionary = bucket.stages[0]
	stage.item_starts = {"pipsport": "p0"}
	stage.pressure_pads = [{"id": "winch", "surface_id": "loft", "position_cm": WINCH, "height_cm": 48, "radius_cm": 28}]
	stage.current_legs = [{"from": "post", "to": "desk", "when": {"pad_id": "winch"}}]
	return bucket

## Turn 1: p0 waits, walks to the post box and puts the pipsport in the bucket.
func _turn_one() -> Dictionary:
	var sim := _sim(level, "hand-up", start)
	_still(sim, 60)
	_go(sim, POST)
	var put := _tap(sim)
	_still(sim, 10)
	var state: Dictionary = sim._mechanisms.items.pipsport
	_check(state.spot == "post" and state.holder == "", "Turn 1 puts the pipsport in the bucket at the post box (%s)" % [state])
	if state.spot != "post": return {}
	var record := _record(sim)
	record["put_tick"] = put
	return record

## Turn 2: the live pip winds the bucket away before the replay's put.
func _away_bucket(a: Dictionary) -> void:
	var record := a.duplicate(true)
	record.erase("put_tick")
	var sim := _sim(level, "hand-up", start, record)
	_go(sim, WINCH)
	_check(int(sim.tick) < int(a.put_tick) and sim._carriers_away().has("post"), "The live pip stands on the winch board before the replay's put (%d < %d)" % [sim.tick, a.put_tick])
	var desk := false
	var drifted := false
	while int(sim.tick) <= int(a.put_tick) + 20 and not sim.finished:
		sim.step({})
		var state: Dictionary = sim._mechanisms.items.pipsport
		desk = desk or state.spot == "desk"
		drifted = drifted or sim.snapshot().events.any(func(event: String) -> bool: return event.begins_with("item_drifted:"))
	var state: Dictionary = sim._mechanisms.items.pipsport
	var feet: Dictionary = sim._players.p0
	_check(state.holder == "" and state.spot == "" and state.surface_id == "dock" and int(state.x) == int(feet.x) and int(state.z) == int(feet.z) and int(state.height) == 0, "The replay's put finds no bucket: the pipsport rests on the dock at its feet (%s)" % [state])
	_check(not desk and not drifted, "It never goes to the desk: no teleport to the recording's end")
	_go(sim, OFF_WINCH)
	_still(sim, 10)
	state = sim._mechanisms.items.pipsport
	_check(state.spot == "" and state.surface_id == "dock", "Let go, the bucket comes back empty and the pipsport stays on the dock")
	var b := _record(sim)
	var again := _sim(level, "hand-up", start, record)
	for input: Dictionary in Simulation.expand_recording_inputs(b): again.step(input)
	_check(Canonical.same(_record(again), b), "The turn plays again to the same record")

## Turn 2 winding only after the replay's put: the bucket carries it up.
func _bucket_down(a: Dictionary) -> void:
	var record := a.duplicate(true)
	record.erase("put_tick")
	var sim := _sim(level, "hand-up", start, record)
	_until(sim, int(a.put_tick) + 2)
	_check(sim._mechanisms.items.pipsport.spot == "post", "With nobody winding, the replay's put lands in the bucket")
	_go(sim, WINCH)
	var ticks := int(sim._hoist_ticks.post)
	var early := false
	while int(sim._hoists.post) < ticks and not sim.finished:
		early = early or sim._mechanisms.items.pipsport.spot != "post"
		sim.step({})
	_check(not early and int(sim._hoists.post) == ticks and sim._mechanisms.items.pipsport.spot == "desk", "Wound once it is in, the bucket carries it up and it reaches the desk with the bucket, %d ticks along" % ticks)

## The live pip's own put while the other pip winds rests at its feet too.
func _live_put() -> void:
	var wound: Dictionary = start.duplicate(true)
	wound.players.p1 = {"x": WINCH[0], "z": WINCH[1], "height": 48, "surface_id": "loft"}
	var sim := _sim(level, "hand-up", wound)
	_go(sim, POST)
	_check(sim.context_action().id == "put", "Beside the away bucket the live pip may still put it down")
	_tap(sim)
	var state: Dictionary = sim._mechanisms.items.pipsport
	_check(state.spot == "" and state.surface_id == "dock", "The live pip's put beside the away bucket rests on the dock (%s)" % [state])

## The bucket's travel: the other pip winds from the start (on the winch board
## in the checkpoint) and the test moves it off and on the board.
func _travel() -> void:
	var wound: Dictionary = start.duplicate(true)
	wound.players.p1 = {"x": WINCH[0], "z": WINCH[1], "height": 48, "surface_id": "loft"}
	var sim := _sim(level, "hand-up", wound)
	var leg: Dictionary = level.stages[0].current_legs[0]
	var ticks := int(sim._hoist_ticks.post)
	_check(ticks == CarriedItems.hoist_ticks(level, leg) and ticks > 1 and int(sim._hoists.post) == 0, "The bucket starts at its start with a path %d ticks long" % ticks)
	sim.step({})
	_check(int(sim._hoists.post) == 1 and sim._carriers_away().has("post"), "Wound, it is off its start after one tick and away")
	_go(sim, POST)
	_until_hoist(sim, ticks)
	_check(int(sim._hoists.post) == ticks, "It stops at the top")
	# Down: the winder steps off, and the put lands while the bucket is on its way.
	_wind(sim, false)
	_still(sim, 3)
	_check(int(sim._hoists.post) == ticks - 3, "Let go, it comes back down a tick at a time (%d)" % sim._hoists.post)
	_tap(sim)
	var state: Dictionary = sim._mechanisms.items.pipsport
	_check(int(sim._hoists.post) > 0 and state.spot == "" and state.holder == "" and state.surface_id == "dock", "Put in while it comes down, the pipsport rests on the dock (%s)" % [state])
	var stayed := true
	while int(sim._hoists.post) > 0 and not sim.finished:
		sim.step({})
		stayed = stayed and str(sim._mechanisms.items.pipsport.spot).is_empty()
	_check(stayed and int(sim._hoists.post) == 0, "It stays on the dock while the bucket gets back to the start")
	_check(sim.context_action().id == "take", "Back at the start, the pip takes it up again")
	_tap(sim)
	_tap(sim)
	_check(sim._mechanisms.items.pipsport.spot == "post" and not sim._carriers_away().has("post"), "Put in at the start, it lands in the bucket")
	# Up: drawn by the world's bucket on every tick.
	var holder := Node3D.new()
	root.add_child(holder)
	var post := CarriedItems.spot(level, "post")
	var desk := CarriedItems.spot(level, "desk")
	var from := Vector3(float(post.position_cm[0]), float(post.height_cm), float(post.position_cm[1])) / 100.0
	var to := Vector3(float(desk.position_cm[0]), float(desk.height_cm), float(desk.position_cm[1])) / 100.0
	var piece: RefCounted = CurrentKit.build("bucket", [{"from": from, "to": to, "control_id": "", "value": "", "from_id": "post", "to_id": "desk", "when": leg.when, "ticks": ticks}], holder, Callable(), level.stages[0])
	var bucket: Node3D = piece._legs[0].bucket
	piece.present(sim.snapshot(), true)
	_check(bucket.position.is_equal_approx(from), "The world's bucket stands at the start with the sim's")
	_wind(sim, true)
	var drawn := true
	var rode := true
	var reach := true
	var last := bucket.position
	while int(sim._hoists.post) < ticks and not sim.finished:
		sim.step({})
		var snapshot: Dictionary = sim.snapshot()
		var at := int(snapshot.get("hoists", {}).get("post", -1))
		piece.present(snapshot)
		drawn = drawn and float(piece._legs[0].shown) == float(at) / ticks and not piece.moving() and not bucket.position.is_equal_approx(last)
		last = bucket.position
		if at < ticks:
			var seat: Variant = piece.carry("pipsport", str(sim._mechanisms.items.pipsport.spot))
			rode = rode and sim._mechanisms.items.pipsport.spot == "post" and seat is Vector3 and (seat as Vector3).is_equal_approx(bucket.position + Vector3(0, CurrentKit.SEAT, 0))
			reach = reach and sim.context_action().id != "take"
	_check(drawn, "On every tick the world draws the bucket at the sim's travel over its ticks, with nothing left to animate")
	_check(rode and reach, "The pipsport rides in it, drawn on its floor and out of reach, until it gets to the top")
	_check(sim._mechanisms.items.pipsport.spot == "desk" and bucket.position.is_equal_approx(to), "It reaches the desk the tick the bucket does")
	holder.free()

## Puts the other pip on the winch board or off it.
func _wind(sim: RefCounted, on: bool) -> void:
	var at: Array = WINCH if on else OFF_WINCH
	sim._players.p1.x = at[0]
	sim._players.p1.z = at[1]

func _until_hoist(sim: RefCounted, at: int) -> void:
	while int(sim._hoists.post) < at and not sim.finished: sim.step({})

# --- Helpers -----------------------------------------------------------------------

func _sim(definition: Dictionary, stage_id: String, checkpoint: Dictionary, prior: Dictionary = {}) -> RefCounted:
	var sim := Simulation.new()
	sim.simulation_version = int(definition.simulation_version)
	sim.packed_recordings = true
	sim._reset_trusted(definition, stage_id, checkpoint, prior, "a" if prior.is_empty() else "b", [])
	return sim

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

## A press: a still tick, then the button. Returns the tick it pressed on.
func _tap(sim: RefCounted) -> int:
	sim.step({})
	var at := int(sim.tick)
	sim.step({"interact": true})
	return at

func _still(sim: RefCounted, count: int) -> void:
	for _step in range(count):
		if sim.finished: return
		sim.step({})

func _until(sim: RefCounted, at: int) -> void:
	while int(sim.tick) < at and not sim.finished: sim.step({})

func _record(sim: RefCounted) -> Dictionary:
	return JSON.parse_string(JSON.stringify(sim.export_recording()))

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL: " + message)
