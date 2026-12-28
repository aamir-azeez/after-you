extends RefCounted
## How far a jump gets on a low gravity stage, with a margin on either side, and whether a real one lands.
##   across()  from the numbers (LowGravity.reach_cm): what a jump surely makes, or what it might. Between the two it is too
##             close to call, and a level leaves nothing there: tests/space/states.gd.
##   tries()   over the real flights (core/physical/low_gravity.gd), slow: how many of 90 jumps from one top land on another.
##   boosted() the same off a friend in the air, who jumps from one top while the other lands.
const LowGravity = preload("res://core/physical/low_gravity.gd")
## How a jump is steered, by thirds of its flight: 1 pushes on, 0 lets go, -1 pulls back.
const HABITS := [[1, 1, 1], [1, 0, 0], [0, 1, 1], [1, 1, -1], [0, 0, 1]]
const LONGEST := 260
## How much short of the numbers a jump is still trusted, and how much past them it might yet land (cm across, cm up).
const MARGIN_CM := 10
const MARGIN_UP_CM := 5
## LowGravity.reach_cm is from a pip's middle with every edge's grip in it; off a floor a pip starts its footing inside the edge, not past it.
const EDGE_CM := LowGravity.BODY * 2

## The furthest gap a jump crosses to something `up` cm higher (lower: negative): `sure`ly, or perhaps. -1 for none.
static func across(low: Dictionary, up: int, sure: bool) -> int:
	var far := LowGravity.reach_cm(low, up + (MARGIN_UP_CM if sure else -MARGIN_UP_CM))
	if far < 0: return -1
	return maxi(0, far - EDGE_CM - MARGIN_CM) if sure else far + MARGIN_CM

## Jumps from top `a` to top `b` as `sim` stands, each [Rect2, how round, height]: [how many landed on one of `ids`, tries].
static func tries(sim: RefCounted, a: Array, b: Array, on: String, ids: Array) -> Array:
	var slot := "p0"
	var kept: Dictionary = sim._players.duplicate(true)
	var bonks: bool = sim._bonks
	sim._bonks = false
	var landed := 0
	var made := 0
	var from: Rect2 = a[0].grow(a[1] - 1.0) if on.begins_with(LowGravity.ON) else a[0].grow(-LowGravity.BODY)
	var to: Rect2 = b[0].grow(-LowGravity.BODY) if b[1] == 0.0 else b[0]
	var start := to.get_center().clamp(from.position, from.end)
	var aside := (to.get_center() - start).orthogonal().normalized()
	for off: float in [0.0, -12.0, 12.0, -40.0, 40.0, -90.0]:
		var at := (start + aside * off).clamp(from.position, from.end)
		for aim: Vector2 in [at.clamp(to.position, to.end), to.get_center(), (at.clamp(to.position, to.end) + to.get_center()) / 2.0]:
			var way := Vector2i(((aim - at).normalized() * 100.0).round())
			for habit: Array in HABITS:
				made += 1
				var end := _play(sim, slot, {"x": int(at.x), "z": int(at.y), "height": int(a[2]), "surface_id": on}, way, habit, true)
				if not end.is_empty() and str(end.surface_id) in ids: landed += 1
	sim._players = kept
	sim._bonks = bonks
	sim.finished = false
	return [landed, made]

## Jumps off a friend in the air as `sim` stands: the friend jumps from top `a` ([Rect2, how round, height], surface `on`), for one of
## the tops `down` ([Rect2, ...]) or up and back, and the pip on its head presses at the top of that and steers for `b`:
## [how many landed on one of `ids` with the friend down safely, tries].
static func boosted(sim: RefCounted, a: Array, b: Array, on: String, ids: Array, down: Array) -> Array:
	var kept: Dictionary = sim._players.duplicate(true)
	var bonks: bool = sim._bonks
	sim._bonks = false
	var landed := 0
	var made := 0
	var from: Rect2 = a[0].grow(a[1] - 1.0) if on.begins_with(LowGravity.ON) else a[0].grow(-LowGravity.BODY)
	var to: Rect2 = b[0].grow(-LowGravity.BODY) if b[1] == 0.0 else b[0]
	var ways: Array = []
	var toward := func(aim: Vector2, start: Vector2) -> Vector2i: return Vector2i(((aim - start).normalized() * 100.0).round())
	for top: Array in [b] + down:
		var start: Vector2 = (top[0] as Rect2).get_center().clamp(from.position, from.end)
		for at: Vector2 in [start, to.get_center().clamp(from.position, from.end)]:
			# On all the way, or back again after so many ticks: 16 is as far out as a pip gets and still comes back.
			for turns: int in [LONGEST, 16, 14, 8, 0]: ways.append([at, toward.call((top[0] as Rect2).get_center().clamp(top[0].position, top[0].end), at), turns])
	for way: Array in ways:
		for habit: Array in [[1, 1, 1], [1, 0, 0], [1, 1, -1]]:
			made += 1
			sim._players.p0 = {"x": int(way[0].x), "z": int(way[0].y), "height": int(a[2]), "surface_id": on}
			sim._players.p1 = {"x": int(way[0].x), "z": int(way[0].y), "height": int(a[2]) + LowGravity.HEAD_CM, "surface_id": "on:p0", "off": [0, 0]}
			sim._drowned = {}
			var pressed := -1
			for tick in range(LONGEST):
				var was := LowGravity.places(sim)
				sim._low_was = was
				sim._events = []
				var flown := maxi(0, int(was.flights.p0))
				var push: int = 0 if way[2] == 0 or not sim._players.p0.has("air") else 1 if flown < int(way[2]) else -1
				var mine: Vector3i = was.p1
				var now := Vector2(mine.x, mine.z)
				var aim: Vector2i = toward.call(now.clamp(to.position, to.end).lerp(to.get_center(), 0.3), now)
				var steer: int = habit[mini((tick - pressed) / (int(sim._low.ticks) / 3), 2)] if pressed >= 0 else 0
				var friend := {"x": way[1].x * push, "z": way[1].y * push, "action": false}
				var rider := {"x": aim.x * steer, "z": aim.y * steer, "action": false}
				if tick == 0: friend[LowGravity.PRESS] = true
				if pressed < 0 and int(was.flights.p0) == int(sim._low.up):
					rider[LowGravity.PRESS] = true
					pressed = tick
				LowGravity.move(sim, friend, "p0")
				LowGravity.move(sim, rider, "p1")
				for slot: String in ["p0", "p1"]: LowGravity.settle(sim, slot, was)
				if not sim._drowned.is_empty() or pressed >= 0 and not sim._players.p0.has("air") and not sim._players.p1.has("air"): break
			if sim._drowned.is_empty() and str(sim._players.p1.surface_id) in ids: landed += 1
	sim._players = kept
	sim._bonks = bonks
	sim._drowned = {}
	sim.finished = false
	return [landed, made]

## The surface one jump from top `a` comes down on, "" for a fall: from the place on it nearest top `b`, steered onto that by the
## stick all the way, as a player steers by the mark below.
static func steered(sim: RefCounted, a: Array, b: Array, on: String) -> String:
	var slot := "p0"
	var kept: Dictionary = sim._players.duplicate(true)
	var bonks: bool = sim._bonks
	sim._bonks = false
	sim._events = []
	sim._drowned = {}
	var from: Rect2 = a[0].grow(-LowGravity.BODY) if a[1] == 0.0 else a[0]
	var to: Rect2 = b[0].grow(-LowGravity.BODY) if b[1] == 0.0 else b[0]
	var at := to.get_center().clamp(from.position, from.end)
	var aim := at.clamp(to.position, to.end)
	sim._players[slot] = {"x": int(at.x), "z": int(at.y), "height": int(a[2]), "surface_id": on}
	for tick in range(LONGEST):
		var was := LowGravity.places(sim)
		var off := ((aim - Vector2(was[slot].x, was[slot].z)) / 60.0).limit_length(1.0) * 100.0
		var frame := {"x": roundi(off.x), "z": roundi(off.y), "action": false}
		if tick == 0: frame[LowGravity.PRESS] = true
		sim._low_was = was
		LowGravity.move(sim, frame, slot)
		LowGravity.settle(sim, slot, was)
		if not sim._drowned.is_empty() or not sim._players[slot].has("air"): break
	var end := "" if not sim._drowned.is_empty() else str(sim._players[slot].surface_id)
	sim._players = kept
	sim._bonks = bonks
	sim._drowned = {}
	sim.finished = false
	return end

## Where one move ends, {} for a fall.
static func _play(sim: RefCounted, slot: String, from: Dictionary, way: Vector2i, habit: Array, jump: bool) -> Dictionary:
	sim._players[slot] = from.duplicate(true)
	sim._events = []
	sim._drowned = {}
	var third := int(sim._low.ticks) / 3
	for tick in range(LONGEST):
		var push: int = habit[mini(tick / third, 2)]
		var frame := {"x": way.x * push, "z": way.y * push, "action": false}
		if jump and tick == 0: frame[LowGravity.PRESS] = true
		var was := LowGravity.places(sim)
		sim._low_was = was
		LowGravity.move(sim, frame, slot)
		LowGravity.settle(sim, slot, was)
		if not sim._drowned.is_empty():
			sim._drowned = {}
			return {}
		if sim._players[slot].has("air"): continue
		_took = tick + 1
		if jump or tick >= 7: break
	return sim._players[slot]

static func _cell(player: Dictionary, grid: int) -> String:
	return "%s %d %d" % [player.surface_id, floori(int(player.x) / float(grid)), floori(int(player.z) / float(grid))]

static var _took := 0

## The fewest ticks in which `slot`'s pip gets from where it stands to within `near` cm of `to`, on floor `floor_id`, over the
## real flights; -1 when that takes over `limit`. A thrown item in the air longer than this can be caught by its own thrower.
static func quickest(sim: RefCounted, slot: String, to: Vector2, floor_id: String, near: int, limit: int, grid: int = 40) -> int:
	var first: Dictionary = sim._players[slot].duplicate(true)
	var waiting: Dictionary = {0: [first]}
	var seen: Dictionary = {}
	var best := -1
	for ticks in range(limit + 1):
		for from: Dictionary in waiting.get(ticks, []):
			if best >= 0: break
			if str(from.surface_id) == floor_id and Vector2(from.x, from.z).distance_to(to) <= near:
				best = ticks
				break
			var cell := _cell(from, grid)
			if seen.has(cell): continue
			seen[cell] = true
			var straight := roundi(rad_to_deg((to - Vector2(from.x, from.z)).angle()))
			for turn: int in [0, 15, -15, 30, -30, 50, -50, 75, -75, 110, -110, 180]:
				var way := Vector2i((Vector2.from_angle(deg_to_rad(straight + turn)) * 100.0).round())
				for jump: bool in [false, true]:
					var end := _play(sim, slot, from, way, [1, 1, 1], jump)
					if end.is_empty(): continue
					var at := ticks + _took
					if at + int((Vector2(end.x, end.z).distance_to(to) - near) / 8.0) > limit: continue
					if not waiting.has(at): waiting[at] = []
					waiting[at].append(end)
		waiting.erase(ticks)
		if best >= 0: break
	sim._players[slot] = first
	sim.finished = false
	return best
