extends RefCounted
## How far a jump gets on a low gravity stage, with a margin on either side, and whether a real one lands.
##   across()  from the numbers (LowGravity.reach_cm): what a jump surely makes, or what it might. Between the two it is too
##             close to call, and a level leaves nothing there: tests/space/states.gd.
##   tries()   over the real flights (core/physical/low_gravity.gd), slow: how many of 90 jumps from one top land on another.
const LowGravity = preload("res://core/physical/low_gravity.gd")
## How a jump is steered, by thirds of its flight: 1 pushes on, 0 lets go, -1 pulls back.
const HABITS := [[1, 1, 1], [1, 0, 0], [0, 1, 1], [1, 1, -1], [0, 0, 1]]
const LONGEST := 260
## How much short of the numbers a jump is still trusted, and how much past them it might yet land (cm across, cm up).
const MARGIN_CM := 10
const MARGIN_UP_CM := 5
## LowGravity.reach_cm is from a pip's middle with every edge's grip in it; off a floor's edge a jump was measured this much
## shorter (test_low_gravity.gd: 384 of 406 on level ground).
const EDGE_CM := 22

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
		LowGravity.move(sim, frame, slot)
		LowGravity.settle(sim, slot, was)
		if not sim._drowned.is_empty():
			sim._drowned = {}
			return {}
		if sim._players[slot].has("air"): continue
		if jump or tick >= 7: break
	return sim._players[slot]
