extends SceneTree
## Low gravity where bodies meet edges and each other (core/physical/low_gravity.gd), on the first space level with bare
## floors and crates set down beside it: a top is a landing or a wall, never something a pip sinks through.
const Play = preload("res://tests/space/play.gd")
const Registry = preload("res://services/chapter_registry.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const KEY := "space-01@1"
## Where the bare floors begin, far from the level's own.
const X := 4000
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_ledges()
	_crates()
	_gaps()
	print("LOW GRAVITY EDGES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A ledge as high as a jump, taken off for from every distance: on it, or down in front of it.
func _ledges() -> void:
	var furthest := 0
	for up: int in [100, 99, 98, 60]:
		for away in range(80, 290, 3):
			var play := _on([_floor("low", 0, 600, 0), _floor("ledge", 600, 900, up)], {"p0": _at(600 - away, "low")})
			play.give({"jump": true, "move_x": 1.0})
			var landed := _across(play, "a ledge %d cm up, from %d cm" % [up, away])
			_check(landed in ["low", "ledge"], "It lands before or on the ledge %d cm up from %d cm: '%s'" % [up, away, landed])
			if landed == "ledge" and up == 100: furthest = maxi(furthest, away)
	_check(furthest >= 200, "A ledge a metre up is reached from two metres away (%d cm)" % furthest)
	var over := _on([_floor("low", 0, 600, 0), _floor("ledge", 600, 900, 101)], {"p0": _at(450, "low")})
	over.give({"jump": true, "move_x": 1.0})
	_check(_across(over, "a ledge over a metre up") == "low", "A ledge a centimetre over the jump stays out of reach")

## Walking off a crate toward another as high: over to it, or down between them.
func _crates() -> void:
	var reached := 0
	for gap in range(8, 90, 2):
		var play := _on([_floor("ground", 0, 900, 0)], {"p0": _at(170, "on:one", 60)}, [_crate("one", 120, 220), _crate("two", 220 + gap, 320 + gap)])
		var landed := ""
		for _tick in range(20):
			play.give({"move_x": 1.0})
			if play.me().has("air") or str(play.me().surface_id) == "on:two": break
		landed = _across(play, "two crates %d cm apart" % gap)
		_check(landed in ["ground", "on:two"], "From crate to crate over %d cm it comes down on something: '%s'" % [gap, landed])
		if landed == "on:two": reached = maxi(reached, gap)
	_check(reached >= 30, "A gap of 30 cm between crates is walked off and over (%d cm)" % reached)

## Walking off a floor with a lower one in the gap: over to the far floor, or down into the gap.
func _gaps() -> void:
	for gap in range(16, 120, 2):
		for way: float in [1.0, 0.7]:
			var play := _on([_floor("near", 0, 300, 100), _floor("far", 300 + gap, 700, 100), _floor("ditch", 0, 700, 0)], {"p0": _at(250, "near", 100)})
			for _tick in range(20):
				play.give({"move_x": way, "move_z": 1.0 - way})
				if play.me().has("air"): break
			var landed := _across(play, "a gap of %d cm" % gap)
			_check(landed == "far" if gap <= 40 else landed in ["far", "ditch"], "Over a gap of %d cm it comes down on '%s'" % [gap, landed])

## Holds the stick right until the pip is down: where. It is never inside a floor or a crate under its top.
func _across(play: RefCounted, label: String) -> String:
	for _tick in range(240):
		var me: Dictionary = play.me()
		if not me.has("air") or play.sim.finished: break
		for solid: Dictionary in play.sim._low.floors + play.sim._low.boxes:
			if int(solid.top) > int(me.height) and LowGravity._apart(Vector2i(int(me.x), int(me.z)), solid.rect) == 0 and int(me.air[0]) > 0:
				_check(false, "It sinks through '%s': %s, %s" % [solid.id, label, me])
				return "inside"
		play.give({"move_x": 1.0})
	return str(play.me().surface_id)

func _on(floors: Array, players: Dictionary, crates: Array = [], turns: Array = []) -> RefCounted:
	var level: Dictionary = Registry.definition(KEY).duplicate(true)
	level.islands.append_array(floors)
	level.obstacles.append_array(crates)
	return Play.turn(KEY, "", turns, {}, players, level)

static func _floor(id: String, from: int, to: int, height: int) -> Dictionary:
	return {"id": id, "rect_cm": [X + from, 0, X + to, 400], "height_cm": height}

static func _crate(id: String, from: int, to: int) -> Dictionary:
	return {"id": id, "surface_id": "ground", "rect_cm": [X + from, 100, X + to, 300], "top_cm": 60}

static func _at(x: int, surface: String, height: int = 0, z: int = 200) -> Dictionary:
	return {"x": X + x, "z": z, "height": height, "surface_id": surface}

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
		print("FAIL: " + label)
