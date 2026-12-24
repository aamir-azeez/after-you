extends SceneTree
## Low gravity (core/physical/low_gravity.gd) on its test level (tests/low_gravity/level.gd):
## - one value: without the field nothing is planned and throws keep their ticks; the jump is the stone hop's, scaled;
## - everything solid is stood on at the height its data gives, which is the drawn prop's;
## - the witness finishes the stage in three turns, each turn's record replays exactly through the real proof, from a
##   kept start world as from the turns played again, a turn handed over in mid-air included;
## - the friend's head: stood on, carried along, and a boost no lone jump makes; a carrying pip cannot jump;
## - one pip alone, wherever it jumps (tests/low_gravity/search.gd), never leaves the yard and the porch.
const Play = preload("res://tests/low_gravity/play.gd")
const Level = preload("res://tests/low_gravity/level.gd")
const Dressing = preload("res://tests/low_gravity/dressing.gd")
const Search = preload("res://tests/low_gravity/search.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const Proof = preload("res://core/physical/two_pair_proof.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
const RecordingPrimitives = preload("res://core/physical/recording_primitives.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const Props = preload("res://presentation/kit/props.gd")
var checks := 0
var failures := 0
var level: Dictionary

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	Level.register()
	level = Level.definition()
	_data()
	_tops()
	_heads()
	_header()
	_witness()
	_alone()
	print("LOW GRAVITY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _data() -> void:
	_check(StageBlocks.problems(Level.source()).is_empty() and PiecesRules.problems(level).is_empty(), "The level is sound: %s %s" % [StageBlocks.problems(Level.source()), PiecesRules.problems(level)])
	var plain := Catalog.definition("first-steps@2")
	_check(LowGravity.plan(plain, plain.stages[0], []).is_empty() and LowGravity.slowed(plain, 90) == 90, "A level without the field has none of it")
	var low := LowGravity.plan(level, level.stages[0], [])
	_check(int(low.rise) == 100 and int(low.ticks) == 64 and LowGravity.rise(low, 32) == 100 and LowGravity.rise(low, 64) == 0, "At a fifth of the gravity the stone hop goes five times as high for five times as long")
	_check(LowGravity.slowed(level, 80) == 181, "A throw takes the square root of that longer")

## Each solid prop is stood on where something of it is drawn (a bench's seat is under its back, a pot's rim under its leaves).
func _tops() -> void:
	for spec: Dictionary in Dressing.PROPS:
		if not spec.has("solid"): continue
		var holder := Node3D.new()
		root.add_child(holder)
		var drawn := Props.build(spec, holder, 0.0, true)
		var top := 0.0
		for node: Node in drawn.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			if mesh.name != &"ContactShadow": top = maxf(top, (mesh.global_transform * mesh.get_aabb()).end.y)
		var given := 0
		for circle: Array in spec.solid: given = maxi(given, int(circle[3]))
		_check(given <= top * 100.0 + 2.0 and given >= top * 100.0 * 0.55, "The %s at %s stands %d cm and is drawn %.0f cm tall" % [spec.kind, spec.at, given, top * 100.0])
		holder.free()

func _witness() -> void:
	var found := Play.witness(level)
	print("  ", found.notes)
	var last: RefCounted = found.plays[2]
	_check(last.sim.complete, "Three turns finish the stage (%s, %s)" % [last.sim.commit_reason(), last.sim._players])
	var turns: Array = found.turns.map(func(turn: Dictionary) -> Dictionary: return _json(turn))
	_replays(turns)
	for turn: Dictionary in turns: print("  turn of %d ticks, %d jumps, %d bytes" % [turn.duration_ticks, LowGravity.parse(turn.get("jumps", "")).size(), JSON.stringify(turn).length()])
	# Turn 2 is in mid-air as turn 1's time runs out, so turn 3 takes over a world with a pip in flight.
	var a := Play.turn(level)
	a.go(Vector2(-560, 250))
	var one := _json(a.sim.export_recording())
	var b := Play.turn(level, [one])
	b.until(int(one.duration_ticks) - 30)
	b.jump(Vector2(-600, 200))
	b.idle(20)
	var two := _json(b.sim.export_recording())
	var c := Play.turn(level, [one, two])
	_check(c.friend().has("air"), "Turn 3 takes over with the friend in mid-air: %s" % [c.friend()])
	c.jump(Vector2(-300, 260))
	c.idle(40)
	_replays([one, two, _json(c.sim.export_recording())])

func _replays(turns: Array) -> void:
	var begin := Catalog.initial_checkpoint(level)
	var proof := Proof.new(Catalog, Simulation, Play.RULES, Simulation.CURRENT_SIMULATION_VERSION)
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
	var alone := Play.turn(level, [], near)
	_check(alone.jump(Vector2(0, 30)) == "yard", "One jump from the yard comes back down to the yard")
	var a := Play.turn(level, [], near)
	a.idle(100)
	for _step in range(20): a.give({"move_x": 1.0})
	a.idle(200)
	var one: Dictionary = a.sim.export_recording()
	var b := Play.turn(level, [one], near)
	_check(b.jump(Vector2(0, 200)) == "on:p0", "A jump comes down on the friend's head: %s" % [b.me()])
	var stood: Dictionary = b.me().duplicate()
	b.until(130)
	_check(str(b.me().surface_id) == "on:p0" and int(b.me().x) > int(stood.x) + 60, "Its walk carries whoever stands on it: %s" % [b.me()])
	_check(int(b.friend().x) == int(a.sim._players.p0.x), "And walks as it was played: %s" % [b.friend()])
	var c := Play.turn(level, [one], near)
	c.jump(Vector2(0, 200))
	_check(c.jump(Vector2(0, 20)) == "shelf", "From the head the shelf is a jump away: %s" % [c.me()])
	var d := Play.turn(level, [], {"p0": _at(-430, 190), "p1": near.p1})
	d.press()
	_check(d.sim.holds_item("p0"), "It picks the lantern up")
	d.give({"jump": true})
	_check(not d.me().has("air") and "jump_full:p0" in d.sim.snapshot().events, "Hands that carry can't jump, and it says so")

func _header() -> void:
	_check(LowGravity.parse(LowGravity.header([3, 40, 700])) == [3, 40, 700], "The header reads back")
	for bad: Variant in ["", "a", "3,5", "03", "9,3", "50", 4, "1, 9"]: _check(not LowGravity.header_error(bad, 50).is_empty(), "%s is no header" % [bad])
	var play := Play.turn(level)
	play.idle(5)
	_check(not play.sim.export_recording().has(LowGravity.RECORD_KEY), "A turn without a jump has none")
	for _press in range(8): play.give({"jump": true})
	_check(play.sim.export_recording().get(LowGravity.RECORD_KEY) == "5,11", "A held press is one press: %s" % [play.sim.export_recording().get(LowGravity.RECORD_KEY)])
	var frames := RecordingPrimitives.expand_recording_inputs(play.sim.export_recording())
	_check(frames[5].get("jump") == true and not frames[6].has("jump"), "And comes back on its tick")

func _alone() -> void:
	for slot: String in ["p0", "p1"]:
		var thorough := "--thorough" in OS.get_cmdline_user_args() 
		var sim: RefCounted = Play.turn(level).sim
		var found := Search.reach(sim, slot, 30, 16, Search.HABITS) if thorough else Search.reach(sim, slot)
		print("  %s alone: %d places on %d surfaces, %d flights in %d ms" % [slot, found.cells, found.surfaces.size(), found.flights, found.ms])
		if thorough: print("  ", found.surfaces)
		for surface: String in ["shelf", "lookout", "rock-low", "rock-high"]: _check(not found.surfaces.has(surface), "%s alone never gets to the %s" % [slot, surface])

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
