extends RefCounted
## Carried items and currents, two generic journey pieces under rules 20
## (open_controls.gd PIECES_RULES_VERSION: the tide rules with open controls
## and open turns, 19, plus the new pieces). They play only where a definition
## declares them, so a rules 20 level without items plays exactly as before.
##
## The definition (all optional):
##   "items": [{"id", "at", "carry"}]: things a pip can carry ("carry" true,
##       the default: the pipsport) or that only float ("carry": false: a
##       raft). "at" is where it starts: an item spot id, "p0"/"p1" on that
##       pip's back, or "away": not in the level yet, so nothing shows and
##       nobody takes it until a stage's item_starts puts it somewhere. Looks
##       come from the "carried_item" piece slot.
##   "item_spots": [{"id", "surface_id", "position_cm", "height_cm",
##       "radius_cm"?}]: named places an item rests (a post box, a stamp desk,
##       a hook) or floats ("surface_id": "": out on the water, out of reach).
##   a bridge or stair with "hands": true (a ladder, a rope bridge): it needs
##       both hands. A pip that steps onto it carrying an item drops the item
##       at its foot (dropped_at) and the turn ends, as a drowning does
##       (core/journey/simulation.gd _drop_on_hands); the level graph and the
##       design solver treat it as a dead end.
## Each stage (optional):
##   "item_starts": {item id: spot id, "p0"/"p1" or "away"}: where the item is
##       when the stage starts; otherwise where the stage before left it.
##   "current_legs": [{"from", "to", "control_id", "value", "when"?, "stop"?}]:
##       the current. An item resting at spot `from` moves to spot `to` on any
##       tick its control shows `value`, `when` holds and `stop` does not (both
##       Seven.predicate trees: a held water-gate board stops it, and it drifts
##       on once the board is let go or a gate the leg needs opens). Then it
##       takes no other leg on that same value until the wheel turns or a pip
##       handles it: one leg per turn of the wheel, never two legs a tick.
##       So an item put on a lift's hook with its wheel right goes up at once,
##       and one resting at a leg's start with the wheel already right drifts
##       on the stage's first tick (as the design solver's start settle does).
##       Legs are tried in order and the first that may go is taken, so two
##       legs from one spot on one value send it one of two ways (one needs a
##       board held, the next is stopped by it). A leg with no control_id goes
##       while its `when` holds (a sack lift wound from a winding board).
##       Its carrier (a bucket or sack on a line) travels: it winds a tick
##       further up its path while `when` holds and `stop` does not and a
##       tick back down otherwise, hoist_ticks for the whole way, and the
##       world draws it where the simulation has it (kit/pieces/current.gd).
##       An item in it rides with it and reaches `to` only when it gets
##       there; let go on the way, it rides back down still in the bucket.
##       Off its start (not at tick 0) the bucket is away from `from`: an
##       item there is out of reach, and one put down in that ring (the live
##       pip's or the friend's replay's) rests loose at the pip's feet and the
##       bucket comes back empty, so the live world wins over what the
##       recording did, as a replayed pip falls where a floor has moved away
##       (simulation.gd _carriers_away, lay's `gone`). A wound leg's `from`
##       starts no other leg of its stage.
##       A leg with "loses": true carries the item away for good: it floats
##       off to its `to` spot (on open water, no surface) and the turn ends at
##       once ("floated" on the drowned record: the item's id), the live pip's
##       turn or the friend's replay alike (core/journey/simulation.gd).
##   A pan: a pad that holds while a pip stands on it or an item rests at the
##       item spot of the same id ({"any": [{"pad_id": id}, {"item_id", "spot_id": id}]},
##       written by train/new-pieces-b's pan block), so the pipsport is a weight.
##
## The state: mechanisms.items {id: {"holder", "spot", "x", "z", "height",
## "surface_id"}}, in the checkpoint like controls, so it rides into the next
## stage. Held: holder "p0"/"p1", the rest empty. Away: spot "away", the rest
## empty. Resting: holder "", at a spot
## (spot id and its place) or loose where it was put down (spot ""): on an
## island, or on a platform's stop (pieces_rules.gd), which carries it to the
## same spot on the next stop when it moves, as it carries a pip
## (core/journey/simulation.gd _move_platforms).
##
## Playing (core/journey/simulation.gd): one action button, as for levers
## ("Pick up", "Put down", "Hand over"), after controls and levers. A pip
## holds one item. Pick up within PICK_REACH_CM on the item's floor and
## height (a platform's item at whichever stop it stands). Put down on an
## island (snapped to an item spot it stands in) or on the stop a platform
## stands at (a lift, a raft), never on another crossing.
## Hand over to the other pip when they meet: on one floor within
## HAND_REACH_CM, or at the two ends of a "hands" crossing while it is open
## (hand it up the ladder; a shut trapdoor stops the hand up too). A pip on a
## "hands" crossing takes nothing.
## The friend's replay presses through this same code by its recorded inputs,
## in the one world (runtime.gd), p0 first on a tick both press: its take finds
## nothing if the live pip took the item first, its give finds no one out of
## reach, and loaded it drops its item on a "hands" crossing, as the live pip does.
## Limits: a float ("carry": false) opens crossings through gates
## ({"item_id", "spot_id"}); carrying a pip or an item is a platform's job
## (pieces_rules.gd), not the current's. An item on a platform weighs no pan:
## a pan holds only what rests at its own item spot.
##
## Throws (a stage's "throws", optional): [{"id", "mark": {"position_cm",
## "surface_id", "height_cm", "radius_cm"}, "to": an item spot id,
## "flight_ticks", "catch_cm"}]. A pip holding an item ("Throw") while it stands
## in a throw's mark throws it toward the spot `to` (a landing). It flies
## flight_ticks on an arc from over the thrower's head, and while it flies it
## rests nowhere: holder, spot and surface_id empty, x, z and height where the
## arc has it. In its last CATCH_WINDOW_TICKS a pip with empty hands standing
## within catch_cm of the landing, on its floor, catches it, p0 first.
## Otherwise it lands at the landing spot, where anyone picks it up. Either
## pip throws and catches, the friend's replay as the live pip. A stage never completes while an
## item flies (core/journey/simulation.gd _may_complete), so a checkpoint never
## holds one. Nothing in a throw names a level: First Steps throws the seed
## from the loft's edge, and Relay Isles can throw from its plate.
##
## Fall takes (a stage's "fall_takes", optional): [{"drop_id", "item_id"}]. A pip
## that falls through the level's drop `drop_id` and lands with empty hands
## takes item `item_id` at once if it rests loose on the floor it lands on
## (core/journey/simulation.gd _take_on_fall), as if it had pressed Pick up: for a
## stage where the thing to take lies where a pip lands. Nothing in it names a level.
##
## Fit spots (an item spot with "fits": true): the item is fitted there, not put
## down, so the action reads LABELS.fit (put_label); the action and its rules are
## put's, so a recording is unchanged.
##
## Predicate terms (Seven.predicate, the level graph, the server's
## protocol-items.ts): {"item_id", "carried": true} while a pip holds it;
## {"item_id", "spot_id"} while it rests at that spot.
## {"item_id", "surface_id"} while it rests anywhere on that floor, at a spot or loose.
## Pure static code shared by the engine, the catalogs, the level tools and
## the server's mirror; it preloads only open_controls.gd and pieces_rules.gd.
const OpenControls = preload("res://core/physical/open_controls.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const Solid = preload("res://core/solid_footprint.gd")
const RULES := OpenControls.PIECES_RULES
## How near a pip's centre must be to an item to pick it up (cm).
const PICK_REACH_CM := 40
## How near two pips' centres must be to hand an item over on one floor, and
## how near each must stand to its end of a "hands" crossing (cm).
const HAND_REACH_CM := 56
## A spot's radius when it gives none (cm).
const SPOT_RADIUS_CM := 30
## A pip's body radius (runtime.gd PLAYER_RADIUS), for a solid spot
## (core/solid_footprint.gd): a pip walks round it and takes or puts there
## from within its reach_cm of the edge, the spot's radius no longer counting.
const BODY_CM := Solid.BODY_CM
## Heights within this many cm count as level (stair ends, pip heights).
const LEVEL_CM := 2
const ACTS := ["take", "put", "give", "throw"]
const LABELS := {"take": "Pick up", "put": "Put down", "give": "Hand over", "throw": "Throw", "fit": "Fit"}
## A throw leaves this far over the thrower's floor, rises this far over its
## straight line at the middle, and may be caught in its last ticks (cm, ticks).
const THROW_LIFT_CM := 75
const THROW_ARC_CM := 150
const CATCH_WINDOW_TICKS := 15
const STATE_KEYS := ["holder", "spot", "x", "z", "height", "surface_id"]
## The place of an item not in the level (yet, or any more): no spot may take the name.
const AWAY := "away"
## A wound leg's carrier runs this fast along its path (cm a second): up off
## its start to HOIST_OVER_CM over the higher of its two spots, across under
## the line, and down onto its end (kit/pieces/current.gd draws that path).
const HOIST_CM_A_SECOND := 240
const HOIST_OVER_CM := 12

## Whether rules `version` play carried items and currents.
static func on(version: int) -> bool:
	return version in RULES

## Whether `level` declares any item (and so keeps mechanisms.items).
static func declared(level: Dictionary) -> bool:
	return not level.get("items", []).is_empty()

## The item state on `slot`'s back.
static func held(slot: String) -> Dictionary:
	return {"holder": slot, "spot": "", "x": 0, "z": 0, "height": 0, "surface_id": ""}

## The item state resting at item spot `spot`.
static func at_spot(spot: Dictionary) -> Dictionary:
	return {"holder": "", "spot": str(spot.id), "x": int(spot.position_cm[0]), "z": int(spot.position_cm[1]), "height": int(spot.get("height_cm", 0)), "surface_id": str(spot.get("surface_id", ""))}

## The state of an item that is not in the level (AWAY).
static func away() -> Dictionary:
	return {"holder": "", "spot": AWAY, "x": 0, "z": 0, "height": 0, "surface_id": ""}

## Whether `state` is an item that is not in the level.
static func is_away(state: Dictionary) -> bool:
	return str(state.get("spot", "")) == AWAY

## The state of an item placed at `place`: a slot, AWAY, or an item spot id ({} if none).
static func placed(level: Dictionary, place: String) -> Dictionary:
	if place in ["p0", "p1"]: return held(place)
	if place == AWAY: return away()
	var found := spot(level, place)
	return {} if found.is_empty() else at_spot(found)

## mechanisms.items for `level` as it starts: each item at its "at".
static func initial(level: Dictionary) -> Dictionary:
	var items: Dictionary = {}
	for item: Dictionary in level.get("items", []): items[str(item.id)] = placed(level, str(item.get("at", "")))
	return items

static func spot(level: Dictionary, id: String) -> Dictionary:
	for found: Dictionary in level.get("item_spots", []):
		if str(found.id) == id: return found
	return {}

static func item(level: Dictionary, id: String) -> Dictionary:
	for found: Dictionary in level.get("items", []):
		if str(found.id) == id: return found
	return {}

## Whether `item` (a definition entry) can be carried at all.
static func carriable(item: Dictionary) -> bool:
	return bool(item.get("carry", true))

## Whether `value` is an item term.
static func is_term(value: Dictionary) -> bool:
	return value.has("item_id")

## An item term on `mechanisms` (see the header).
static func holds(value: Dictionary, mechanisms: Dictionary) -> bool:
	var state: Variant = mechanisms.get("items", {}).get(str(value.item_id))
	if not state is Dictionary: return false
	if value.has("carried"): return (not str(state.holder).is_empty()) == bool(value.carried)
	if value.has("spot_id"): return str(state.holder).is_empty() and str(state.spot) == str(value.spot_id)
	if value.has("surface_id"): return str(state.holder).is_empty() and str(state.surface_id) == str(value.surface_id)
	return false

## The item `slot` holds, or "".
static func held_by(items: Dictionary, slot: String) -> String:
	var ids := items.keys()
	ids.sort()
	for id: Variant in ids:
		if str(items[id].holder) == slot: return str(id)
	return ""

## The id of the item `stage` wants resting at item spot `spot_id` (a goal's
## or pad's {"item_id", "spot_id"} term anywhere in its rules), or "".
static func wanted(stage: Dictionary, spot_id: String) -> String:
	return _wanted(stage, spot_id)

static func _wanted(value: Variant, spot_id: String) -> String:
	if value is Dictionary:
		if value.has("item_id") and str(value.get("spot_id", "")) == spot_id and not spot_id.is_empty(): return str(value.item_id)
		for key: Variant in value:
			if str(key) in ["item_spots", "items", "stages"]: continue
			var found := _wanted(value[key], spot_id)
			if not found.is_empty(): return found
	elif value is Array:
		for entry: Variant in value:
			var found := _wanted(entry, spot_id)
			if not found.is_empty(): return found
	return ""

## The ids of `level`'s crossings that need both hands: a "hands" stair or bridge (a ladder, a rope bridge, the
## leap) and every hop row (stepping stones, core/physical/hop_path.gd). The one place that decides it: the drop
## (simulation.gd _drop_on_hands) and the two hands sign (kit/hands_signs.gd) both read this set.
static func hands_routes(level: Dictionary) -> Dictionary:
	var found: Dictionary = {}
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		if bool(route.get("hands", false)) or route.has("hop"): found[str(route.id)] = true
	return found

## Where an item dropped by `player` on crossing `route_id` lands: loose (no
## holder, no spot) at one of the crossing's ends, on that end's floor at that
## end's height, so it can always be picked up again (can_pick). The end is the
## one on floor `from` (the floor the pip stepped on from) when that is one of
## the crossing's two floors, else the end nearest the pip.
static func dropped_at(level: Dictionary, route_id: String, player: Dictionary, from: String) -> Dictionary:
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		if str(route.id) != route_id: continue
		var ends := route_ends(route)
		var floors := end_floors(level, route, ends)
		var at := Vector2i(int(player.x), int(player.z))
		var side := 0 if at.distance_squared_to(Vector2i(int(ends[0].x), int(ends[0].z))) <= at.distance_squared_to(Vector2i(int(ends[1].x), int(ends[1].z))) else 1
		if not from.is_empty() and from != floors[side] and from == floors[1 - side]: side = 1 - side
		var end: Dictionary = ends[side]
		return {"holder": "", "spot": "", "x": int(end.x), "z": int(end.z), "height": int(end.height), "surface_id": floors[side]}
	return {"holder": "", "spot": "", "x": int(player.x), "z": int(player.z), "height": int(player.get("height", 0)), "surface_id": str(player.surface_id)}

## The floor id at each of `route`'s two `ends` (route_ends order): of its from_surface
## and to_surface, the one whose floor touches that end. route_ends puts the lower x or z
## first whichever floor the crossing starts from, so the index is not the floor's.
static func end_floors(level: Dictionary, route: Dictionary, ends: Array) -> Array:
	var from := str(route.get("from_surface", ""))
	var to := str(route.get("to_surface", ""))
	var rects: Dictionary = {}
	for island: Dictionary in level.get("islands", []): rects[str(island.id)] = island.rect_cm
	# A crossing that joins another crossing (not a floor) at one end: the floor takes the end it touches.
	if rects.has(from) != rects.has(to):
		var floor_id := from if rects.has(from) else to
		var other := to if rects.has(from) else from
		return [floor_id, other] if gap(rects[floor_id], ends[0]) <= gap(rects[floor_id], ends[1]) else [other, floor_id]
	if not rects.has(from): return [from, to]
	var straight := gap(rects[from], ends[0]) + gap(rects[to], ends[1])
	var crossed := gap(rects[to], ends[0]) + gap(rects[from], ends[1])
	return [from, to] if straight <= crossed else [to, from]

## How far `end` ({x, z}) lies outside `rect` (0 inside), in cm.
static func gap(rect: Array, end: Dictionary) -> float:
	var near := Vector2(clampi(int(end.x), int(rect[0]), int(rect[2])), clampi(int(end.z), int(rect[1]), int(rect[3])))
	return near.distance_to(Vector2(int(end.x), int(end.z)))

## A crossing's two ends as [{"x", "z", "height"}]: a stair's foot and head
## along its axis, a bridge's ends along its longer side.
static func route_ends(route: Dictionary) -> Array:
	var rect: Array = route.rect_cm
	var axis := 0 if str(route.get("axis", "x" if int(rect[2]) - int(rect[0]) >= int(rect[3]) - int(rect[1]) else "z")) == "x" else 1
	var across := (int(rect[1 - axis]) + int(rect[3 - axis])) / 2
	var low := int(route.get("from_height_cm", route.get("height_cm", 0)))
	var high := int(route.get("to_height_cm", route.get("height_cm", 0)))
	var ends: Array = []
	for at: Array in [[int(rect[axis]), low], [int(rect[axis + 2]), high]]:
		var point := Vector2i.ZERO
		point[axis] = int(at[0])
		point[1 - axis] = across
		ends.append({"x": point.x, "z": point.y, "height": int(at[1])})
	return ends

## Whether `player` stands level with `point` ({height}).
static func _level(player: Dictionary, point: Dictionary) -> bool:
	return absi(int(player.height) - int(point.height)) <= LEVEL_CM

## Whether current leg `leg` is wound (it has no wheel): a bucket or sack
## lift whose carrier travels over ticks while its `when` holds.
static func wound(leg: Dictionary) -> bool:
	return not leg.has("control_id")

## The ticks wound leg `leg` of `level` takes from its start to its end, at
## least one: its path in whole cm at HOIST_CM_A_SECOND, rounded up. Integers
## only, so every device agrees.
static func hoist_ticks(level: Dictionary, leg: Dictionary) -> int:
	var from := spot(level, str(leg.from))
	var to := spot(level, str(leg.to))
	var x := int(to.position_cm[0]) - int(from.position_cm[0])
	var z := int(to.position_cm[1]) - int(from.position_cm[1])
	var path := absi(int(to.get("height_cm", 0)) - int(from.get("height_cm", 0))) + 2 * HOIST_OVER_CM + _root(x * x + z * z)
	return maxi(1, (path * PiecesRules.TICKS_A_SECOND + HOIST_CM_A_SECOND - 1) / HOIST_CM_A_SECOND)

## The whole square root of `value` (0 or more), rounded down.
static func _root(value: int) -> int:
	if value < 2: return value
	var root := value
	var next := (root + 1) / 2
	while next < root:
		root = next
		next = (root + value / root) / 2
	return root

## Whether `player` stands within `reach` of `point` ({x, z, height}) at its height.
static func _by(player: Dictionary, point: Dictionary, reach: int) -> bool:
	return _level(player, point) and Vector2i(int(player.x), int(player.z)).distance_squared_to(Vector2i(int(point.x), int(point.z))) <= reach * reach

## Whether `player` can pick up an item resting as `state`: on its floor, at
## its height, within reach; at a spot of `level`, from anywhere in the ring that
## puts an item there (lay()), so what snaps in can always be taken out again.
static func can_pick(player: Dictionary, state: Dictionary, level: Dictionary = {}) -> bool:
	if not str(state.holder).is_empty() or str(state.surface_id).is_empty() or str(player.surface_id) != str(state.surface_id): return false
	var found := spot(level, str(state.spot)) if not str(state.spot).is_empty() else {}
	if not Solid.of(found).is_empty(): return _level(player, state) and Solid.within_reach(found, Vector2i(int(player.x), int(player.z)), BODY_CM)
	return _by(player, state, PICK_REACH_CM if found.is_empty() else maxi(PICK_REACH_CM, int(found.get("radius_cm", SPOT_RADIUS_CM))))

## Whether `giver` can hand an item to `taker`: on one floor within reach, or
## at the two ends of one "hands" crossing, neither standing on it.
## `routes`: which crossings are open now (a hand up needs its crossing open).
static func can_hand(level: Dictionary, hands: Dictionary, giver: Dictionary, taker: Dictionary, routes: Dictionary) -> bool:
	if hands.has(str(giver.surface_id)) or hands.has(str(taker.surface_id)): return false
	if str(giver.surface_id) == str(taker.surface_id) and _by(giver, taker, HAND_REACH_CM): return true
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		if not hands.has(str(route.id)) or not bool(routes.get(str(route.id), false)): continue
		var ends := route_ends(route)
		if (_by(giver, ends[0], HAND_REACH_CM) and _by(taker, ends[1], HAND_REACH_CM)) or (_by(giver, ends[1], HAND_REACH_CM) and _by(taker, ends[0], HAND_REACH_CM)): return true
	return false

## Where an item put down by `player` rests: exactly in the item spot on its
## floor whose counted ring it stands in (the nearest when rings overlap), else
## at its feet; at its feet on a platform's stop in `stops` (the stage's stops
## the platforms stand at now, by id), where it rides as a pip does; {} on any
## other crossing. A spot in `gone` (its carrier is away now: a wound bucket
## up the line) takes nothing, so the item rests at the pip's feet there.
static func lay(level: Dictionary, player: Dictionary, stops: Dictionary = {}, gone: Dictionary = {}) -> Dictionary:
	var surface := str(player.surface_id)
	if stops.has(surface): return {"holder": "", "spot": "", "x": int(player.x), "z": int(player.z), "height": int(player.height), "surface_id": surface}
	if not level.get("islands", []).any(func(island: Dictionary) -> bool: return str(island.id) == surface): return {}
	var best: Dictionary = {}
	var best_away := 0
	for found: Dictionary in level.get("item_spots", []):
		if str(found.get("surface_id", "")) != surface or gone.has(str(found.id)): continue
		var place := {"x": found.position_cm[0], "z": found.position_cm[1], "height": found.get("height_cm", 0)}
		# A solid spot (a pedestal) takes the item from beside it, on any side.
		var near := Solid.within_reach(found, Vector2i(int(player.x), int(player.z)), BODY_CM) if not Solid.of(found).is_empty() else _by(player, place, int(found.get("radius_cm", SPOT_RADIUS_CM)))
		if not near or not _level(player, place): continue
		var away := Vector2i(int(player.x), int(player.z)).distance_squared_to(Vector2i(int(place.x), int(place.z)))
		if best.is_empty() or away < best_away:
			best = found
			best_away = away
	if not best.is_empty(): return at_spot(best)
	return {"holder": "", "spot": "", "x": int(player.x), "z": int(player.z), "height": int(player.height), "surface_id": surface}

## The label of the put that rests an item as `rest` (lay()): fit at a spot that
## takes a fitted item, put down anywhere else.
static func put_label(level: Dictionary, rest: Dictionary) -> String:
	return LABELS.fit if bool(spot(level, str(rest.get("spot", ""))).get("fits", false)) else LABELS.put

## The drop of `level` a pip went through, from surface `before` to where it
## stands now, or {}.
static func fallen_through(level: Dictionary, before: String, player: Dictionary) -> Dictionary:
	for drop: Dictionary in level.get("drops", []):
		if str(drop.surface_id) == before and str(drop.destination_surface) == str(player.surface_id): return drop
	return {}

## The fall take of `stage` for drop `drop_id`, or {}.
static func fall_take(stage: Dictionary, drop_id: String) -> Dictionary:
	for found: Dictionary in stage.get("fall_takes", []):
		if str(found.drop_id) == drop_id: return found
	return {}

## The throw of `stage` whose mark `player` stands in, or {}.
static func throw_at(stage: Dictionary, player: Dictionary) -> Dictionary:
	for found: Dictionary in stage.get("throws", []):
		var mark: Dictionary = found.mark
		if str(player.surface_id) == str(mark.surface_id) and _by(player, {"x": mark.position_cm[0], "z": mark.position_cm[1], "height": mark.get("height_cm", 0)}, int(mark.get("radius_cm", SPOT_RADIUS_CM))): return found
	return {}

## The state of an item in flight, `elapsed` of `duration` ticks from `from`
## ({x, z, height}) to `to`, on its arc.
static func flying(from: Dictionary, to: Dictionary, elapsed: int, duration: int) -> Dictionary:
	var x := int(from.x) + (int(to.x) - int(from.x)) * elapsed / duration
	var z := int(from.z) + (int(to.z) - int(from.z)) * elapsed / duration
	var height := int(from.height) + (int(to.height) - int(from.height)) * elapsed / duration + 4 * THROW_ARC_CM * elapsed * (duration - elapsed) / (duration * duration)
	return {"holder": "", "spot": "", "x": x, "z": z, "height": height, "surface_id": ""}

## The state of a thrown item `elapsed` of `duration` ticks along its straight slide from
## `from` to `to` ({x, z, height}): where its arc came down to where it comes to rest.
static func sliding(from: Dictionary, to: Dictionary, elapsed: int, duration: int) -> Dictionary:
	var x := int(from.x) + (int(to.x) - int(from.x)) * elapsed / duration
	var z := int(from.z) + (int(to.z) - int(from.z)) * elapsed / duration
	var height := int(from.height) + (int(to.height) - int(from.height)) * elapsed / duration
	return {"holder": "", "spot": "", "x": x, "z": z, "height": height, "surface_id": ""}

## Whether item state `state` is in flight (resting nowhere, held by nobody).
static func in_flight(state: Dictionary) -> bool:
	return str(state.holder).is_empty() and str(state.spot).is_empty() and str(state.surface_id).is_empty()

## Whether `player` stands where it catches a throw to `landing` (an item
## spot): on its floor, within `reach` of it.
static func can_catch(player: Dictionary, landing: Dictionary, reach: int) -> bool:
	return str(player.surface_id) == str(landing.get("surface_id", "")) and _by(player, {"x": landing.position_cm[0], "z": landing.position_cm[1], "height": landing.get("height_cm", 0)}, reach)

## What in `level` needs these pieces. [] when none.
static func uses(level: Dictionary) -> Array:
	var found: Array = []
	if declared(level): found.append("items")
	if not hands_routes(level).is_empty(): found.append("hands crossings")
	for stage: Dictionary in level.get("stages", []):
		if not stage.get("current_legs", []).is_empty(): found.append("current on %s" % stage.id)
		if not stage.get("item_starts", {}).is_empty(): found.append("item starts on %s" % stage.id)
		if not stage.get("throws", []).is_empty(): found.append("throws on %s" % stage.id)
	return found

## Shapes the engine relies on. [] when sound.
static func problems(level: Dictionary) -> Array:
	var found: Array = []
	if not uses(level).is_empty() and not on(int(level.get("simulation_version", 0))):
		found.append("items, currents and hands crossings need rules %d" % OpenControls.PIECES_RULES_VERSION)
	var islands: Dictionary = {}
	for island: Dictionary in level.get("islands", []): islands[str(island.id)] = island
	var spots: Dictionary = {}
	for place: Variant in level.get("item_spots", []):
		if not place is Dictionary or not place.has("id") or not place.get("position_cm") is Array or place.position_cm.size() != 2:
			found.append("an item spot needs an id and a position_cm")
			continue
		var surface := str(place.get("surface_id", ""))
		if spots.has(str(place.id)) or str(place.id) in ["p0", "p1", AWAY]: found.append("item spot %s is named twice, as a pip or %s" % [place.id, AWAY])
		if not surface.is_empty() and not islands.has(surface): found.append("item spot %s stands on %s, which is not an island" % [place.id, surface])
		spots[str(place.id)] = place
	var ids: Dictionary = {}
	for entry: Variant in level.get("items", []):
		if not entry is Dictionary or not entry.has("id"):
			found.append("an item needs an id")
			continue
		if ids.has(str(entry.id)): found.append("item %s is listed twice" % entry.id)
		ids[str(entry.id)] = entry
		var at := str(entry.get("at", ""))
		if not spots.has(at) and at != AWAY and not (at in ["p0", "p1"] and carriable(entry)): found.append("item %s starts at %s, no item spot%s" % [entry.id, at, "" if carriable(entry) else " (a float never rides a pip)"])
	var held_at_start: Dictionary = {}
	for entry: Dictionary in ids.values():
		if str(entry.get("at", "")) in ["p0", "p1"]:
			if held_at_start.has(entry.at): found.append("%s starts holding two items" % entry.at)
			held_at_start[entry.at] = true
	for stage: Dictionary in level.get("stages", []):
		var controls: Dictionary = {}
		for control: Dictionary in stage.get("controls", []): controls[str(control.id)] = control
		# A wound leg's carrier is known by its start, which starts no other leg.
		var starts_at: Dictionary = {}
		var wound_at: Dictionary = {}
		for leg: Variant in stage.get("current_legs", []):
			if not leg is Dictionary: continue
			var from := str(leg.get("from", ""))
			if starts_at.has(from) and (wound_at.has(from) or wound(leg)): found.append("%s: a wound current leg from %s shares its start with another leg" % [stage.id, from])
			starts_at[from] = true
			if wound(leg): wound_at[from] = true
		var starts: Variant = stage.get("item_starts", {})
		if not starts is Dictionary: found.append("%s: item_starts must map item ids to places" % stage.id)
		else:
			for id: Variant in starts:
				if not ids.has(str(id)) or placed(level, str(starts[id])).is_empty(): found.append("%s: item_starts puts %s at %s" % [stage.id, id, starts[id]])
		for thrown: Variant in stage.get("throws", []):
			if not thrown is Dictionary or not thrown.has("id") or not thrown.get("mark") is Dictionary or not thrown.mark.get("position_cm") is Array:
				found.append("%s: a throw needs an id and a mark with a position_cm" % stage.id)
				continue
			if not islands.has(str(thrown.mark.get("surface_id", ""))): found.append("%s: throw %s's mark stands on %s, which is not an island" % [stage.id, thrown.id, thrown.mark.get("surface_id", "")])
			if not spots.has(str(thrown.get("to", ""))) or str(spots.get(str(thrown.get("to", "")), {}).get("surface_id", "")).is_empty(): found.append("%s: throw %s lands at %s, no item spot on a floor" % [stage.id, thrown.id, thrown.get("to", "")])
			for key: String in ["flight_ticks", "catch_cm"]:
				var value: Variant = thrown.get(key)
				if not (value is int or (value is float and value == floor(value))) or int(value) < CATCH_WINDOW_TICKS or int(value) > 600: found.append("%s: throw %s's %s must be a whole number from %d to 600" % [stage.id, thrown.id, key, CATCH_WINDOW_TICKS])
		var drop_ids: Dictionary = {}
		for drop: Dictionary in level.get("drops", []): drop_ids[str(drop.id)] = true
		for taken: Variant in stage.get("fall_takes", []):
			if not taken is Dictionary or not drop_ids.has(str(taken.get("drop_id", ""))) or not ids.has(str(taken.get("item_id", ""))): found.append("%s: a fall take needs a drop and an item of the level" % stage.id)
		for leg: Variant in stage.get("current_legs", []):
			if not leg is Dictionary:
				found.append("%s: a current leg must be a dictionary" % stage.id)
				continue
			if not spots.has(str(leg.get("from", ""))) or not spots.has(str(leg.get("to", ""))) or str(leg.get("from", "")) == str(leg.get("to", "")): found.append("%s: a current leg runs from %s to %s, two different item spots" % [stage.id, leg.get("from", ""), leg.get("to", "")])
			var control: Dictionary = controls.get(str(leg.get("control_id", "")), {})
			if not leg.has("control_id"):
				if not leg.get("when") is Dictionary: found.append("%s: a current leg from %s with no control_id needs a when" % [stage.id, leg.get("from", "")])
			elif control.is_empty() or str(leg.get("value", "")) not in control.get("values", []).map(func(v: Variant) -> String: return str(v)): found.append("%s: a current leg from %s turns on %s=%s, which no selector of the stage shows" % [stage.id, leg.get("from", ""), leg.get("control_id", ""), leg.get("value", "")])
			for key: String in ["when", "stop"]:
				if leg.has(key) and not leg[key] is Dictionary: found.append("%s: a current leg's %s must be a predicate" % [stage.id, key])
			if leg.has("loses"):
				if not leg.loses is bool: found.append("%s: a current leg's loses must be true or false" % stage.id)
				elif bool(leg.loses) and not str(spots.get(str(leg.get("to", "")), {}).get("surface_id", "")).is_empty(): found.append("%s: a current leg that loses its item floats it to open water, but %s stands on a floor" % [stage.id, leg.get("to", "")])
	return found
