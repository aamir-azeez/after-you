extends SceneTree
## Squeezing past a pip at rest (core/physical/runtime.gd _rests, _room_past, _squeeze):
## - on every narrow crossing, at its mouths and along stepping stones, a friend whose turn is
##   over lets you through, whichever way you come;
## - let go halfway and you walk (or hop) on until you stand clear, so nobody ends in the other;
## - that turn plays back past you to the same spot while you stand where you were, and nobody falls;
## - where there is room, or on a stone that holds one pip, the friend at rest is as solid as
##   ever, and a pip that has stirred, or whose turn still plays, bonks and is knocked off as ever.
## The places are looked up in the levels by name, none is told to the rule.
const Registry = preload("res://services/chapter_registry.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")
const HopPath = preload("res://core/physical/hop_path.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const Bonk = preload("res://tests/test_pip_bonk.gd")
## Where a friend at rest used to block the only way: [level, crossing].
const NARROW := [["the-wishing-well@2", "garden-plank"], ["the-wishing-well@2", "rope-walk"], ["the-wishing-well@2", "cliff-steps"], ["the-wishing-well@2", "long-stair"], ["the-wishing-well@2", "well-ladder"],
	["sleeping-lighthouse@3", "gallery-ladder"], ["conservatory@3", "court-return"], ["conservatory@3", "room-return"], ["long-way-home@4", "garden-arch"], ["long-way-home@4", "garden-door"]]
const STONES := [["fog-marsh@1", "reed-stones"], ["fog-marsh@1", "swirl-stones"]]
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	Registry.new_runs_bonk = true
	for place: Array in NARROW: _crossing(place[0], place[1])
	for place: Array in STONES: _stones(place[0], place[1])
	_every_crossing()
	_lets_go()
	_ends_halfway()
	_room_stays_solid()
	_any_angle()
	_sinking_stones()
	_beside_a_lift()
	_still_moving()
	_same_from_any_tick()
	print("PIP SQUEEZE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(message)
	print("FAIL: " + message)

static func _route(level: Dictionary, id: String) -> Dictionary:
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		if str(route.id) == id: return route
	return {}

## The way along `route`: up a stair, else between its two shores.
static func _axis(level: Dictionary, route: Dictionary) -> int:
	if route.has("axis"): return 0 if route.axis == "x" else 1
	var rect: Array = route.rect_cm
	var middle := Vector2i((int(rect[0]) + int(rect[2])) / 2, (int(rect[1]) + int(rect[3])) / 2)
	for island: Dictionary in level.islands:
		var shore: Array = island.rect_cm
		if int(island.height_cm) == int(route.height_cm) and (int(shore[2]) == int(rect[0]) or int(shore[0]) == int(rect[2])) and middle.y > int(shore[1]) and middle.y < int(shore[3]): return 0
	return 1

## The level's first stage with `route` open and the first pip to move ("you") and its friend at
## `you` and `friend`, both [x, z] on the crossing or the floor it leads to.
func _start(key: String, id: String, you: Vector2i, friend: Vector2i, chain: Array = []) -> RefCounted:
	var level := Registry.definition(key)
	# The Wishing Well's bucket would knock whoever waits on the plank off it.
	for stage: Dictionary in level.stages: stage.erase("swings")
	var route := _route(level, id)
	var checkpoint := Registry.initial_checkpoint(key)
	if id not in checkpoint.mechanisms.latched_bridges: checkpoint.mechanisms.latched_bridges.append(id)
	checkpoint.mechanisms.latched_bridges.sort()
	var first := str(_sim(key, level, checkpoint).active_slot)
	for slot: String in ["p0", "p1"]: checkpoint.players[slot] = _on(level, route, you if slot == first else friend)
	checkpoint.checkpoint_hash = Catalog.checkpoint_hash(checkpoint)
	return _sim(key, level, checkpoint, chain)

static func _sim(key: String, level: Dictionary, checkpoint: Dictionary, chain: Array = []) -> RefCounted:
	var sim: RefCounted = Registry.simulation_script(key).new()
	sim.simulation_version = Bonk._rules(level)
	sim._reset_trusted(level, str(level.stages[0].id), checkpoint, {} if chain.is_empty() else chain[-1], "a" if chain.is_empty() else "b", chain.slice(0, maxi(0, chain.size() - 1)))
	return sim

## A pip standing at `at`: on the crossing, else on the island there at the height of its near end.
static func _on(level: Dictionary, route: Dictionary, at: Vector2i) -> Dictionary:
	var rect: Array = route.rect_cm
	var height := PipContact._height(route, at)
	if at.x > int(rect[0]) and at.x < int(rect[2]) and at.y > int(rect[1]) and at.y < int(rect[3]): return {"x": at.x, "z": at.y, "height": height, "surface_id": str(route.id)}
	for island: Dictionary in level.islands:
		var floor: Array = island.rect_cm
		if int(island.height_cm) == height and at.x >= int(floor[0]) and at.x <= int(floor[2]) and at.y >= int(floor[1]) and at.y <= int(floor[3]): return {"x": at.x, "z": at.y, "height": height, "surface_id": str(island.id)}
	return {}

static func _stick(axis: int, way: int) -> Dictionary:
	return {"move_x": float(way)} if axis == 0 else {"move_z": float(way)}

## Holds `input` for `count` ticks: what was heard of bonks and squeezes.
static func _hold(sim: RefCounted, input: Dictionary, count: int) -> Array:
	var heard: Array = []
	for _tick in range(count):
		if sim.finished: break
		sim.step(input)
		for event: String in sim._events:
			if event.begins_with("bonk:") or event.begins_with("squeeze:"): heard.append(event)
	return heard

## [spots along the crossing for the friend, where you start, way] for both ways over it.
func _ways(route: Dictionary, axis: int) -> Array:
	var rect: Array = route.rect_cm
	var low := int(rect[axis])
	var high := int(rect[axis + 2])
	var middle := Vector2i((int(rect[0]) + int(rect[2])) / 2, (int(rect[1]) + int(rect[3])) / 2)
	var found: Array = []
	for way: int in [1, -1]:
		var start := middle
		start[axis] = low - 20 if way > 0 else high + 20
		for along: int in [low + (high - low) / 3, middle[axis], high - 20]:
			var friend := middle
			friend[axis] = along
			if absi(friend[axis] - start[axis]) >= PipContact.BODY_CM: found.append([friend, start, way])
	return found

func _crossing(key: String, id: String) -> void:
	var level := Registry.definition(key)
	var route := _route(level, id)
	var axis := _axis(level, route)
	var length := int(route.rect_cm[axis + 2]) - int(route.rect_cm[axis])
	for each: Array in _ways(route, axis):
		var way: int = each[2]
		if str(route.get("one_way", "")) == "up" and (int(route.to_height_cm) > int(route.from_height_cm)) != (way > 0): continue
		var where := "%s/%s from %s past %s" % [key, id, each[1], each[0]]
		if _on(level, route, each[1]).is_empty(): continue
		var first := _start(key, id, each[1], each[0])
		var you: String = first.active_slot
		var heard := _hold(first, _stick(axis, way), (length + 40) / 8 + 4)
		var over := (Bonk._at(first, you)[axis] - (each[0] as Vector2i)[axis]) * way
		_check(heard == ["squeeze:" + you] and over >= PipContact.BODY_CM and Bonk._at(first, first.memory_slot) == each[0], "%s: you get by (%s, %d past, %s)" % [where, heard, over, Bonk._at(first, first.memory_slot)])
		_replays(where, first, func(chain: Array) -> RefCounted: return _start(key, id, each[1], each[0], chain), each[0])

## The turn `first` played back beside its friend, who stands still where it was: past it, to the same spot.
func _replays(where: String, first: RefCounted, start: Callable, stood: Vector2i) -> void:
	_hold(first, {}, 30)
	var ended := Bonk._at(first, first.active_slot)
	var record := Bonk._turn(first)
	var second: RefCounted = start.call([record])
	var ticks := int(record.duration_ticks)
	var heard := _hold(second, {}, ticks)
	_check(heard == ["squeeze:" + str(second.memory_slot)] and Bonk._at(second, second.memory_slot) == ended and Bonk._at(second, second.active_slot) == stood and second._drowned.is_empty() and not second.finished, "%s: it plays back past you, and you stay (%s, %s and %s, %s)" % [where, heard, Bonk._at(second, second.memory_slot), ended, Bonk._at(second, second.active_slot)])
	var again: RefCounted = start.call([record])
	_hold(again, {}, ticks)
	_check(again.world_hash() == second.world_hash(), "%s: the same every time" % where)

func _stones(key: String, id: String) -> void:
	var level := Registry.definition(key)
	var route := _route(level, id)
	var axis := _axis(level, route)
	var row: Dictionary = HopPath.rows_for(level, "pip-squeeze-" + id).filter(func(each: Dictionary) -> bool: return str(each.id) == id)[0]
	var middle := (int(route.rect_cm[1 - axis]) + int(route.rect_cm[3 - axis])) / 2
	for way: int in [1, -1]:
		for index: int in [1, row.stones.size() - 2]:
			var friend := Vector2i(middle, middle)
			friend[axis] = (int(row.stones[index][0]) + int(row.stones[index][1])) / 2
			var before: Array = row.stones[index - way]
			var start := friend
			start[axis] = (int(before[0]) + int(before[1])) / 2
			var where := "%s/%s from %s over %s" % [key, id, start, friend]
			var first := _start(key, id, start, friend)
			var you: String = first.active_slot
			var heard: Array = []
			for _tick in range(150):
				if (Bonk._at(first, you)[axis] - friend[axis]) * way > 70 and not first._players[you].has("hop"): break
				heard.append_array(_hold(first, _stick(axis, way), 1))
			_check(heard == ["squeeze:" + you] and (Bonk._at(first, you)[axis] - friend[axis]) * way > 70, "%s: you hop on over its stone (%s, %s)" % [where, heard, Bonk._at(first, you)])
			_replays(where, first, func(chain: Array) -> RefCounted: return _start(key, id, start, friend, chain), friend)
		# Let go as you land on its stone: on to the next, never two on one.
		var own := Vector2i(middle, middle)
		var stone: Array = row.stones[2]
		own[axis] = (int(stone[0]) + int(stone[1])) / 2
		var from := own
		from[axis] = (int(row.stones[2 - way][0]) + int(row.stones[2 - way][1])) / 2
		var stops := _start(key, id, from, own)
		_hold(stops, _stick(axis, way), 12)
		_hold(stops, {}, 120)
		var ends := Bonk._at(stops, stops.active_slot)
		_check(stops._drowned.is_empty() and not stops._squeezing and HopPath.stone_at([row], ends.x, ends.y) != HopPath.stone_at([row], own.x, own.y) and not stops._players[stops.active_slot].has("hop"), "%s/%s: let go, and you never rest on the friend's stone (%s, %s)" % [key, id, ends, own])
		_replays("%s/%s let go" % [key, id], stops, func(chain: Array) -> RefCounted: return _start(key, id, from, own, chain), own)

## Every crossing of every level, a friend at rest in the middle of it: no room to go round it on
## exactly those too narrow for two (PipContact.is_narrow), from either side.
func _every_crossing() -> void:
	for key: String in Registry.shared_keys():
		var level := Registry.definition(key)
		var sim := _sim(key, level, Registry.initial_checkpoint(key))
		for id: String in sim._routes: sim._routes[id] = true
		for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
			if route.has("hop") or not str(route.get("owner_slot", "")).is_empty(): continue
			var axis := _axis(level, route)
			var rect: Array = route.rect_cm
			var middle := Vector2i((int(rect[0]) + int(rect[2])) / 2, (int(rect[1]) + int(rect[3])) / 2)
			var friend := _on(level, route, middle)
			var narrow := PipContact.is_narrow(PipContact.spans(level, sim._routes, friend, sim.memory_slot)[1 - axis])
			for way: int in [1, -1]:
				sim._players[sim.memory_slot] = friend
				var out: Array = sim._straight(sim.active_slot, friend, axis, -way, PipContact.BODY_CM)
				# Not down a ladder that is only climbed, nor where the crossing starts off a ledge.
				if int(out[1]) < PipContact.BODY_CM: continue
				sim._players[sim.active_slot] = out[0]
				_check(sim._room_past(sim.active_slot) != narrow, "%s/%s: %s for two (from %s)" % [key, route.id, "no room" if narrow else "room", PipContact.at(out[0])])

## Let go at any tick of it, on a plank, a ladder and at a crossing's mouth: you end clear of your friend.
func _lets_go() -> void:
	for place: Array in [["the-wishing-well@2", "garden-plank", 0], ["the-wishing-well@2", "well-ladder", 0], ["sleeping-lighthouse@3", "gallery-ladder", 0], ["conservatory@3", "court-return", 30], ["the-wishing-well@2", "garden-plank", 70]]:
		var level := Registry.definition(place[0])
		var route := _route(level, place[1])
		var axis := _axis(level, route)
		var rect: Array = route.rect_cm
		var friend := Vector2i((int(rect[0]) + int(rect[2])) / 2, (int(rect[1]) + int(rect[3])) / 2)
		# In the middle, or on the floor beyond its far end.
		if place[2] > 0: friend[axis] = int(rect[axis + 2]) + int(place[2])
		var start := friend
		start[axis] -= PipContact.BODY_CM + 4
		if _on(level, route, friend).is_empty() or _on(level, route, start).is_empty(): continue
		for held in range(1, 15):
			var sim := _start(place[0], place[1], start, friend)
			_hold(sim, _stick(axis, 1), held)
			_hold(sim, {}, 20)
			var ends := Bonk._at(sim, sim.active_slot)
			_check(ends.distance_to(friend) >= PipContact.BODY_CM and not sim._squeezing and Bonk._at(sim, sim.memory_slot) == friend, "%s/%s: let go after %d ticks, you end clear (%s, %s)" % [place[0], place[1], held, ends, friend])
			if held not in [4, 9]: continue
			var second := _start(place[0], place[1], start, friend, [Bonk._turn(sim)])
			_hold(second, {}, sim.tick)
			_check(Bonk._at(second, second.memory_slot) == ends and Bonk._at(second, second.active_slot) == friend and second._drowned.is_empty(), "%s/%s: and it plays back so (%s, %s)" % [place[0], place[1], Bonk._at(second, second.memory_slot), ends])

## A turn that ran out halfway past the friend: in the next one the friend, left alone, walks clear.
func _ends_halfway() -> void:
	var friend := Vector2i(1400, 16)
	var start := friend - Vector2i(PipContact.BODY_CM + 4, 0)
	var first := _start("the-wishing-well@2", "well-ladder", start, friend)
	_hold(first, _stick(0, 1), 8)
	var chain := [Bonk._turn(first)]
	var second := _start("the-wishing-well@2", "well-ladder", start, friend, chain)
	_check(first._squeezing and _hold(second, {}, 40) == ["squeeze:" + str(second.memory_slot)] and not second._squeezing, "A turn may end halfway")
	var ends := Bonk._at(second, second.active_slot)
	_check(ends.distance_to(Bonk._at(second, second.memory_slot)) >= PipContact.BODY_CM and second._drowned.is_empty(), "And the next one parts them (%s, %s)" % [ends, Bonk._at(second, second.memory_slot)])
	chain.append(Bonk._turn(second))
	var third := _start("the-wishing-well@2", "well-ladder", start, friend, chain)
	_hold(third, {}, 40)
	_check(Bonk._at(third, third.memory_slot) == ends and third._drowned.is_empty(), "As its replay shows (%s, %s)" % [Bonk._at(third, third.memory_slot), ends])

## In the open, along a wall and on a bridge two pips fit on, a friend at rest is solid.
func _room_stays_solid() -> void:
	var lane := Bonk.LANE
	for place: Array in [[0, [-500, lane], [-400, lane]], [0, [-330, 0], [-160, 0]], [PipContact.PASS_CM, [-330, 0], [-160, 0]], [0, [-330, 40], [-160, 40]]]:
		var level: Dictionary = Bonk._level(place[0])
		var sim: RefCounted = Bonk._begin(level, Bonk._opening(level, place[1], place[2]))
		_check(_hold(sim, Bonk.EAST, 60) == ["bonk:into:p0"] and Bonk._at(sim, "p0").x < int(place[2][0]) - 45, "Where there is room round a friend it is solid (%s, %s)" % [place, Bonk._at(sim, "p0")])

## The stick held at any angle, sliding along the edges, from the middle and from off it, over
## narrow floors and one with room, both ways: while you stand where you stood, that turn plays
## back tick for tick as it was walked, the squeeze's first and last tick included.
func _any_angle() -> void:
	var squeezed := 0
	for width: int in [48, 64, 112]:
		var level: Dictionary = Bonk._level(width)
		var edge := width / 2 - PipContact.FOOT_CM
		for way: int in [1, -1]:
			for beside: Array in [[0, 0], [edge, -edge], [-edge, 0]]:
				var opening: Dictionary = Bonk._opening(level, [-160 - 100 * way, beside[0]], [-160, beside[1]])
				for degrees in range(0, 71, 10) + [45]:
					var lean := Vector2.from_angle(deg_to_rad(degrees))
					var stick := {"move_x": lean.x * way, "move_z": lean.y}
					var first: RefCounted = Bonk._begin(level, opening)
					var walked := _trace(first, stick, 45) + _trace(first, {}, 20)
					var second: RefCounted = Bonk._begin(level, opening, [Bonk._turn(first)])
					var played := _trace(second, {}, walked.size())
					var parts := 0
					while parts < mini(walked.size(), played.size()) and walked[parts] == played[parts]: parts += 1
					if walked.any(func(tick: Array) -> bool: return tick[2]): squeezed += 1
					_check(played == walked and second._drowned.is_empty(), "%d cm wide, %d degrees off, way %d, %s: it plays back as walked (from tick %d: %s, walked %s)" % [width, degrees, way, beside, parts, played.slice(parts, parts + 1), walked.slice(parts, parts + 1)])
	_check(squeezed > 60, "And most of them squeezed past (%d)" % squeezed)

## [p0's spot, p1's, whether they squeeze past] after each tick of holding `input`.
static func _trace(sim: RefCounted, input: Dictionary, count: int) -> Array:
	var found: Array = []
	for _tick in range(count):
		if sim.finished: break
		sim.step(input)
		found.append([Bonk._at(sim, "p0"), Bonk._at(sim, "p1"), sim._squeezing])
	return found

## Onto a stone that sinks under two you never squeeze, from either side: you bonk and spring back.
func _sinking_stones() -> void:
	var level := Registry.definition("the-falls@1")
	var stage: Dictionary = level.stages[-1]
	for gate: Dictionary in stage.gates:
		if gate.route_id in stage.sinking: gate.erase("when")
	var rows := HopPath.rows_for(level, "pip-squeeze-sinking").filter(func(row: Dictionary) -> bool: return row.id in stage.sinking)
	var spots: Array = [[[10760, -434], "look"]]
	for row: Dictionary in rows:
		for stone: Array in row.stones: spots.append([[(int(stone[0]) + int(stone[1])) / 2, (int(row.rect[1]) + int(row.rect[3])) / 2], str(row.id)])
	spots.append([[11520, -434], "rock"])
	for index in range(1, spots.size() - 1):
		for way: int in [1, -1]:
			var from := index - way
			if spots[from][1] == spots[index][1]: continue
			var first: RefCounted = Bonk._stage("the-falls@1", level, level.stages.size() - 1, spots[from][0], spots[from][1], spots[index][0], [], 0, spots[index][1])
			# Stones take both hands, so nobody carries anything here.
			for item: Dictionary in first._mechanisms.items.values(): item.merge({"holder": "", "x": 13000, "z": -300, "height": 940, "surface_id": "far"}, true)
			var heard := _hold(first, _stick(0, way), 60)
			_check(not heard.is_empty() and heard.all(func(event: String) -> bool: return event == "bonk:into:p0") and first._drowned.is_empty() and str(first._players.p0.surface_id) == spots[from][1], "%s to %s: a stone that sinks under two is never shared (%s, %s)" % [spots[from], spots[index], heard, first._drowned])

## A lift travelling somewhere does not ask for the way round again each tick, and riding one, as you
## did in the friend's turn, is not stirring.
func _beside_a_lift() -> void:
	var level := Registry.definition("the-falls@1")
	var held: RefCounted = Bonk._stage("the-falls@1", level, 1, [4500, -500], "loft", [4700, -500])
	held._decks["wheel"] = {"from": [5553, -350, 440], "done": 0, "ticks": 200}
	_check(_hold(held, Bonk.EAST, 60) == ["bonk:into:p0"] and held._decks.has("wheel") and held.room_asks == 1, "Held against a friend while a lift travels it asks once (%d)" % held.room_asks)
	# What the look past a friend never reads asks nothing again: a lever that opens no hatch, a ball.
	var asked: Array = held._room_key("p0").duplicate(true)
	held._mechanisms.levers["no-hatch"] = true
	for ball: Dictionary in held._mechanisms.props.values(): ball.x = int(ball.x) + 10
	_check(held._room_key("p0") == asked, "A lever with no hatch and a rolling ball keep the answer")
	held.level = held.level.merged({"drops": [{"requires_lever": "no-hatch"}]}, true)
	var open: Array = held._room_key("p0").duplicate(true)
	held._mechanisms.levers["no-hatch"] = false
	_check(held._room_key("p0") != open, "A lever that opens a hatch asks again")
	for active: String in ["p0", "p1"]:
		var rides: RefCounted = Bonk._stage("the-falls@1", level, 1, [5593, -300], "wheel-low", [5593, -300] if active == "p1" else [4700, -500], [], 0, "wheel-low" if active == "p1" else "loft")
		if rides.active_slot != active: continue
		for gate: Array in rides._gate_plan:
			if gate[0] == "wheel-high": gate[1] = null
			elif gate[0] == "wheel-low": gate[1] = {"pad_id": "gate-board"}
		rides.step({})
		_check(str(rides._players[active].surface_id) == "wheel-high" and rides._rests(active), "Carried by a lift you are still at rest (%s)" % rides._players[active])

## On a narrow bridge: a friend who stands there but whose turn still plays is solid until it is
## over, and one who has stirred is knocked off by the replay it would have been safe from.
func _still_moving() -> void:
	var level: Dictionary = Bonk._level(64)
	var opening: Dictionary = Bonk._opening(level, [-160, 0], [-330, 0])
	var waits: RefCounted = Bonk._begin(level, opening)
	_hold(waits, {}, 60)
	var second: RefCounted = Bonk._begin(level, opening, [Bonk._turn(waits)])
	var left: int = second.replay_ticks()
	_check(left > 30 and _hold(second, Bonk.EAST, left) == ["bonk:into:p1"] and Bonk._at(second, "p1").x <= -160 - PipContact.BODY_CM, "While its turn plays you bonk (%s)" % Bonk._at(second, "p1"))
	_check(_hold(second, Bonk.EAST, 30) == ["squeeze:p1"] and Bonk._at(second, "p1").x > -100, "Once it is over you get by (%s)" % Bonk._at(second, "p1"))
	var spots: Dictionary = Bonk._opening(level, [-330, 0], [-160, 0])
	var first: RefCounted = Bonk._begin(level, spots)
	_hold(first, {}, 20)
	_hold(first, Bonk.EAST, 40)
	var record: Dictionary = Bonk._turn(first)
	var still: RefCounted = Bonk._begin(level, spots, [record])
	_check(_hold(still, {}, 60) == ["squeeze:p0"] and still._drowned.is_empty() and Bonk._at(still, "p0") == Bonk._at(first, "p0"), "Where you rested its replay squeezes past you too")
	var stirred: RefCounted = Bonk._begin(level, spots, [record])
	_hold(stirred, Bonk.EAST, 2)
	_check("bonk:off:p1" in _hold(stirred, {}, 60) and stirred.finished and str(stirred._drowned.get("slot", "")) == "p1", "Once you have stirred it knocks you off")
	# However its stick leans, from out on the bridge.
	var nearer: Dictionary = Bonk._opening(level, [-260, 0], [-160, 0])
	for degrees in range(-60, 61, 15):
		var lean := Vector2.from_angle(deg_to_rad(degrees))
		var leans: RefCounted = Bonk._begin(level, nearer)
		_hold(leans, {}, 4)
		_hold(leans, {"move_x": lean.x, "move_z": lean.y}, 60)
		var moved: RefCounted = Bonk._begin(level, nearer, [Bonk._turn(leans)])
		_hold(moved, Bonk.EAST, 2)
		var heard := _hold(moved, {}, 60)
		_check("bonk:off:p1" in heard and str(moved._drowned.get("slot", "")) == "p1" and moved._drowned.has("bonked"), "Its stick %d degrees off too (%s, %s)" % [degrees, heard, Bonk._at(moved, "p1")])

## The saved world holds all of it: a turn taken up from its world at any tick goes on the same.
func _same_from_any_tick() -> void:
	var level: Dictionary = Bonk._level(64)
	var opening: Dictionary = Bonk._opening(level, [-330, 0], [-160, 0])
	var first: RefCounted = Bonk._begin(level, opening)
	_hold(first, Bonk.EAST, 24)
	_hold(first, {}, 20)
	var chain := [Bonk._turn(first)]
	for frames: Array in [[{}, 60], [Bonk.EAST, 60], [Bonk.WEST, 60]]:
		var straight: RefCounted = Bonk._begin(level, opening, chain)
		var same := true
		for tick in range(int(frames[1])):
			if straight.finished: break
			var fresh: RefCounted = Bonk._begin(level, opening, chain)
			fresh.load_world(straight.save_world(), int(straight.handoff_tick) + tick)
			straight.step(frames[0])
			fresh.step(frames[0])
			var worlds := [fresh.save_world(), straight.save_world()]
			# A fall names its own turn's tick.
			for world: Dictionary in worlds: world.get("drowned", {}).erase("tick")
			same = same and worlds[0] == worlds[1]
		_check(same, "Taken up from any tick it goes on the same (%s)" % [frames[0]])
