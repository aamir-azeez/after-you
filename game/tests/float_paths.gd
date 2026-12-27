extends RefCounted
## Where a floating piece may sweep: a current's raft drifts straight from one
## item spot to the next, and a moving platform (a raft on a rope) glides
## straight between its stops. Neither may pass over a floor, a crossing or a
## stair on the way. A current's raft also rests on open water at every end
## spot, never over a floor: a spot beside a floor is a mooring just off its
## edge, and a pip standing at that edge must reach an item resting there
## (core/physical/carried_items.gd can_pick). `problems(level, pins)` names each
## sweep or mooring that fails, for every stage of a level; empty when every
## path stays on open water and every mooring can be reached.
## A bucket or sack hoist (a "current" pin of those styles) carries its item
## through the air, so only the raft's legs are swept.
const CarriedItems = preload("res://core/physical/carried_items.gd")
const Solid = preload("res://core/solid_footprint.gd")
const Hoists = preload("res://presentation/kit/pieces/current.gd")
## The clear water kept round a drifting raft (cm): half its longest side
## (the carried raft is 0.8 x 0.72 m, presentation/kit/pieces/carried_item.gd).
const RAFT_CLEARANCE_CM := 40.0
## A platform's own stop is where it rests, and a floor beside it touches it,
## so a platform may only touch a floor (cm).
const TOUCH_CM := 1.0

static func problems(level: Dictionary, pins: Dictionary) -> Array[String]:
	var found: Array[String] = []
	var solids: Array = []
	for field: String in ["islands", "bridges", "stairs"]:
		for floor: Variant in level.get(field, []):
			if floor is Dictionary and floor.get("rect_cm") is Array and floor.rect_cm.size() == 4: solids.append(floor)
	for stage: Dictionary in level.get("stages", []):
		for leg: Variant in stage.get("current_legs", []):
			if not leg is Dictionary or str(pins.get(str(leg.get("from", "")), "")) in Hoists.HOISTS: continue
			var from := CarriedItems.spot(level, str(leg.from))
			var to := CarriedItems.spot(level, str(leg.to))
			if from.is_empty() or to.is_empty(): continue
			# The raft rests on open water at both ends (a mooring is off its island's edge) and drifts clear of every floor.
			var hit := _first_hit(_point(from), _point(to), Vector2.ONE * RAFT_CLEARANCE_CM, -1.0, solids, [])
			if not hit.is_empty(): found.append("%s: the raft from %s to %s drifts over %s" % [stage.id, leg.from, leg.to, hit])
			for spot: Dictionary in [from, to]:
				var unreached := _unreached(level, spot, solids)
				if not unreached.is_empty() and not found.has(unreached): found.append(unreached)
		for platform: Variant in stage.get("platforms", []):
			# A swing span turns on its post and a cabin hangs from its wheel: they glide over nothing (pieces_rules.gd).
			if not platform is Dictionary or platform.has("pivot_cm") or platform.has("rim"): continue
			var stops: Array = platform.get("stops", []).filter(func(stop: Variant) -> bool: return _rect_of(solids, str(stop)).size() == 4)
			var own: Array = stops.map(func(stop: Variant) -> String: return str(stop))
			for first in range(stops.size()):
				for second in range(first + 1, stops.size()):
					var a: Array = _rect_of(solids, str(stops[first]))
					var b: Array = _rect_of(solids, str(stops[second]))
					var half := Vector2(a[2] - a[0], a[3] - a[1]) / 2.0
					var hit := _first_hit(_middle(a), _middle(b), half, TOUCH_CM, solids, own)
					if not hit.is_empty(): found.append("%s: platform %s between %s and %s glides over %s" % [stage.id, platform.get("id", ""), stops[first], stops[second], hit])
	return found

## "" when a raft resting at `spot` can be picked up (a spot on open water, with
## no floor of its own, is out of reach by design), else what fails: no pip
## standing on the spot's floor, clear of the spot's kept-out circle, reaches it.
static func _unreached(level: Dictionary, spot: Dictionary, solids: Array) -> String:
	var surface := str(spot.get("surface_id", ""))
	if surface.is_empty(): return ""
	var rect := _rect_of(solids, surface)
	if rect.size() != 4: return ""
	var body := CarriedItems.BODY_CM
	var state := CarriedItems.at_spot(spot)
	var middle := _point(spot)
	for x in range(int(rect[0]) + body, int(rect[2]) - body + 1, 2):
		for z in range(int(rect[1]) + body, int(rect[3]) - body + 1, 2):
			if Vector2(x, z).distance_to(middle) > 120.0: continue
			var player := {"x": x, "z": z, "height": int(spot.get("height_cm", 0)), "surface_id": surface}
			if not Solid.blocked([spot], Vector2i(x, z), body) and CarriedItems.can_pick(player, state, level): return ""
	return "the raft moored at %s cannot be reached from %s" % [spot.id, surface]

static func _point(spot: Dictionary) -> Vector2:
	return Vector2(float(spot.position_cm[0]), float(spot.position_cm[1]))

static func _middle(rect: Array) -> Vector2:
	return Vector2(float(rect[0] + rect[2]), float(rect[1] + rect[3])) / 2.0

static func _rect_of(solids: Array, id: String) -> Array:
	for floor: Dictionary in solids:
		if str(floor.id) == id: return floor.rect_cm
	return []

## The id of the first floor not in `skip` that a body of half size `half`
## (cm), its middle running from `a` to `b`, overlaps by more than `slack` cm
## (a negative slack asks for clear water all round), else "".
static func _first_hit(a: Vector2, b: Vector2, half: Vector2, slack: float, solids: Array, skip: Array) -> String:
	for floor: Dictionary in solids:
		if str(floor.id) in skip: continue
		var r: Array = floor.rect_cm
		var grow := half - Vector2.ONE * slack
		if _crosses(a, b, Vector2(r[0], r[1]) - grow, Vector2(r[2], r[3]) + grow): return str(floor.id)
	return ""

## Whether the segment a to b passes through the open box lo to hi (Liang and Barsky).
static func _crosses(a: Vector2, b: Vector2, lo: Vector2, hi: Vector2) -> bool:
	var enter := 0.0
	var leave := 1.0
	var step := b - a
	for axis in range(2):
		if is_zero_approx(step[axis]):
			if a[axis] <= lo[axis] or a[axis] >= hi[axis]: return false
			continue
		var t0 := (lo[axis] - a[axis]) / step[axis]
		var t1 := (hi[axis] - a[axis]) / step[axis]
		enter = maxf(enter, minf(t0, t1))
		leave = minf(leave, maxf(t0, t1))
		if enter >= leave: return false
	return true
