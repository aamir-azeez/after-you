extends SceneTree
## The player keeps the pip in hand, on the real play screen (tests/steady_walk_rig.gd): it turns only to where the stick
## points, whatever stops or carries its feet (a wall, a drop, a jump), and the wobble at a drop is a lean on top of that:
## only for a pip held there, gone as it walks on, never along an edge or in a jump.
const Rig = preload("res://tests/steady_walk_rig.gd")
const EdgeTeeter = preload("res://presentation/kit/edge_teeter.gd")
const RouteBarriers = preload("res://presentation/kit/route_barriers.gd")
const BarrierRefusals = preload("res://presentation/barrier_refusals.gd")
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_rule()
	_carried_along()
	_flights()
	await _edge()
	await _wall()
	await _jump()
	print("STEADY WALK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	print("FAIL: ", what)

## Whether every row with the stick pushed turns the pip to the stick, and the last is drawn so.
func _faces_stick(rows: Array, what: String) -> void:
	var wrong := rows.filter(func(row: Dictionary) -> bool: return row.stick != Vector2.ZERO and absf(angle_difference(row.way, Rig.toward(row.stick))) > 0.02)
	_check(wrong.is_empty(), "%s: the pip turns where the stick points\n%s" % [what, Rig.table(wrong)])
	if rows.back().stick != Vector2.ZERO: _check(absf(angle_difference(rows.back().faces, Rig.toward(rows.back().stick))) < 0.05, "%s: it is drawn facing the stick" % what)

func _calm(rows: Array, what: String) -> void:
	var wobbly := rows.filter(func(row: Dictionary) -> bool: return row.wobble != Vector3.ZERO or row.bump)
	_check(wobbly.is_empty(), "%s: no wobble and no bump\n%s" % [what, Rig.table(wobbly)])

## A pip standing on a raft or a lift that went on under it stands: only one on its way somewhere has the posts looked up.
class Rider extends "res://presentation/island_world.gd":
	var asked := 0
	func _posts() -> Array:
		asked += 1
		return []

func _carried_along() -> void:
	var world := Rider.new()
	var pip := Node3D.new()
	world.actors = {"p0": pip}
	world.actor_targets = {"p0": Vector3(1.0, 0.0, 0.0)}
	world._rides = {"p0": Vector3(0.0, 0.5, 2.0)}
	pip.position = Vector3(1.0, 0.5, 2.0)
	world._standing()
	_check(world.asked == 0, "A pip carried along by what it stands on is not on its way")
	pip.position.x = 0.6
	world._standing()
	_check(world.asked == 1, "one that walks on it is")
	pip.free()
	world.free()

## The shared rule in ticks: a hold, its repeat, a landing.
func _rule() -> void:
	var held := EdgeTeeter.new(30.0)
	var fired: Array = []
	for tick in range(140):
		if held.check("p0", 1.0, Vector2(8, 0), Vector2.ZERO, true) != Vector2.ZERO: fired.append(tick)
	_check(fired == [6, 66, 126], "A pip held at a drop teeters after 0.2 s, then every 2 s: %s" % [fired])
	var lands := EdgeTeeter.new(30.0)
	fired = []
	lands.off_its_feet("p0")
	for tick in range(40):
		if lands.check("p0", 1.0, Vector2(8, 0), Vector2.ZERO, true) != Vector2.ZERO: fired.append(tick)
	_check(fired == [14], "One that comes down held at a drop lands first: %s" % [fired])
	_check(EdgeTeeter.held_back(Vector2(6, 6), Vector2(6, 0)) == Vector2.ZERO and EdgeTeeter.walks_on(Vector2(6, 6), Vector2(6, 0)), "A pip pushed half along an edge walks on")
	_check(not EdgeTeeter.walks_on(Vector2.ZERO, Vector2.ZERO) and not EdgeTeeter.walks_on(Vector2(8, 0), Vector2(2, 0)), "A pip that stands or is held does not")

## In a jump or a stone hop nothing refuses the pip, whatever its flight does with the stick's step.
func _flights() -> void:
	for flight: Dictionary in [{"air": [3, 0, 0, 0, 0, 0, 0, 0]}, {"hop": [1, 0, 2, 0, 60]}]:
		var finder := BarrierRefusals.new()
		finder._definition = {"id": "made-up", "stages": [{"id": "made-up", "version": 1, "islands": [{"id": "rock", "rect_cm": [-100, -100, 0, 100], "height_cm": 0}], "bridges": [], "stairs": []}]}
		finder._stage("made-up")
		var state := {"stage_id": "made-up", "tick": 0, "active_slot": "p0", "bridges": {}, "players": {"p0": {"x": -12, "z": 0, "height": 0, "surface_id": "rock"}}}
		finder._remember(state)
		var refused: Array = []
		var on: Array = []
		for tick in range(1, 60):
			state = state.duplicate(true)
			state.tick = tick
			state.players.p0.erase(flight.keys()[0])
			if tick <= 30: state.players.p0.merge(flight)
			var shown: Dictionary = finder.annotate(state, {"move_x": 1.0, "move_z": 0.0, "interact": false})
			if shown.has("refused"): refused.append(tick)
			if shown.sticks.p0.on: on.append(tick)
			if tick == 1: _check(shown.sticks.p0.way == Vector2.RIGHT, "The stick's way is told in the air")
		_check(refused == [46], "Off its feet (%s) or just landed it never teeters, though it does once it stands pushing: %s" % [flight.keys()[0], refused])
		_check(on == range(1, 31), "Off its feet any wobble is over: %s" % [on])

func _edge() -> void:
	var rig: RefCounted = Rig.new()
	_check(await rig.open(self, "relay-isles@3"), "Relay Isles opens")
	# The west isle's near side is water.
	rig.put(Vector2i(-500, 180), "west")
	var along: Array = await rig.walk(Vector2(0.7, 0.7), 30)
	_faces_stick(along, "Slanted along the water")
	_calm(along, "Slanted along the water")
	_check(along.back().at.y == along[-10].at.y and along.back().at.x > along[-10].at.x, "The rules slide it along the edge")
	rig.put(Vector2i(-500, 180), "west")
	var held: Array = await rig.walk(Vector2(0.3, 0.95), 24)
	_faces_stick(held, "Pushing at the water")
	_check(held.any(func(row: Dictionary) -> bool: return row.wobble.x > 0.2), "A pip held at the water wobbles")
	var off: Array = await rig.walk(Vector2(1, 0), 12)
	_faces_stick(off, "Walking on")
	_calm(off.slice(3), "Walking on, three ticks in")
	_check(off[1].at.x - off[0].at.x == 8 and off[0].at.x - held.back().at.x == 8, "A wobble eats no step")
	await rig.close()

func _wall() -> void:
	var rig: RefCounted = Rig.new()
	_check(await rig.open(self, "the-wishing-well@2"), "The Wishing Well opens")
	# A flower bed stands on the garden from x = 576, z = 208.
	rig.put(Vector2i(530, 270), "garden-east")
	var slide: Array = await rig.walk(Vector2(0.85, -0.5), 16)
	_faces_stick(slide, "Along a wall")
	_calm(slide, "Along a wall")
	_check(slide[10].at.x == slide[7].at.x and slide[10].at.y < slide[7].at.y, "The rules slide it along the wall\n%s" % Rig.table(slide))
	var rest: Array = await rig.walk(Vector2.ZERO, 12)
	_check(rest.all(func(row: Dictionary) -> bool: return absf(angle_difference(row.way, Rig.toward(Vector2(0.85, -0.5)))) < 0.02), "Let go, it stays facing as it did\n%s" % Rig.table(rest))
	await rig.close()

func _jump() -> void:
	var rig: RefCounted = Rig.new()
	_check(await rig.open(self, "space-01@1"), "The first space level opens")
	# A running jump up and down again on the yard, then one turned in the air, then one held at the yard's edge.
	rig.put(Vector2i(-600, 300), "yard")
	await rig.walk(Vector2(1, 0), 8)
	var run: Array = await rig.walk(Vector2(1, 0), 60, true)
	var turned: Array = await rig.walk(Vector2(-1, 0), 14, true) + await rig.walk(Vector2(0, -1), 16) + await rig.walk(Vector2(0, 1), 40)
	for jump: Array in [["A running jump", run], ["A jump turned in the air", turned]]:
		_check(jump[1].any(func(row: Dictionary) -> bool: return row.up) and not jump[1].back().up, "%s goes up and comes down" % jump[0])
		_faces_stick(jump[1], jump[0])
		_calm(jump[1], jump[0])
	# A run up to the yard's edge, off it and down past it.
	rig.put(Vector2i(0, 300), "yard")
	await rig.walk(Vector2(1, 0), 11)
	var off: Array = await rig.walk(Vector2(1, 0), 30, true)
	_check(off[-1].up and off[-1].at.x > 100, "A run off the edge is out over it")
	_faces_stick(off, "A run off the edge")
	_calm(off, "A run off the edge")
	# Pushing at the drop, wobbling, then up and out over it.
	rig.put(Vector2i(60, 300), "yard")
	var leap: Array = await rig.walk(Vector2(1, 0), 12)
	_check(leap.any(func(row: Dictionary) -> bool: return row.wobble.x > 0.05), "Held at the yard's edge it wobbles\n%s" % Rig.table(leap))
	leap = await rig.walk(Vector2(1, 0), 14, true)
	_faces_stick(leap, "A jump off the edge")
	_calm(leap.slice(3), "A jump off the edge, three ticks in")
	await rig.close()
