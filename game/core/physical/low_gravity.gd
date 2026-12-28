extends RefCounted
## Low gravity (space levels): one data value, and a jump.
##
## A level opts in with "gravity": "low" (KINDS), or its own {"percent": p, "jump": true}. Without the field nothing here runs and
## every state, hash and recording is as it was. `percent` is the level's gravity as a share of the ground's: a jump rises
## higher and lasts longer by 100 / percent, and a thrown thing flies slower (slowed()).
##
## How a jump feels, all of it here (the bench tests/space/feel.gd measures it with a sloppy player):
## - A press leaves the ground on its own tick, at the speed the stick asks for or the pip already runs at. The crouch is only drawn.
## - Up fast, a hang at the top, then a fall that gathers speed (rise()). A walk and a turn in the air ease in and out.
## - A press BUFFER_TICKS before a landing, or GRACE_TICKS after walking off an edge, still jumps, and gets no further than one on time.
## - A press straight at a friend is a jump onto its head, from the press on (_set_onto): it leaves as fast as that takes, so it never
##   flies past. One that comes down near a head or a small top is steered onto it (_guide), never faster than it could fly anyway
##   and never back against its own flight. A stick pushed another way ends either.
## - It stands on anything its feet touch (TOP_GRIP_CM is its footing), and walks off only with the stick held out over the edge for LEAN_TICKS.
## - A side takes away only the way into it: the pip slides on, and is on top as soon as its feet clear it.
##
## Everything solid can be stood on. A top is an island, an open crossing, a platform's deck where it is this
## tick, a level obstacle with a "top_cm" (one without is a wall to the sky), a solid prop or control
## (Solid.top_cm, the one place a prop's height comes from), or the other pip's head. Sides are walls until the
## feet clear the top. A "canopy" has none from under it: pips walk below and rise through it. The trunk it hides is nothing to stand
## on, and higher than that the crown is a side like any other. A platform's deck has none either, unless its platform is
## "solid": a pop-up whose paper walls stand under it, straight up from its lowest stop. So only height, distance and what moves keep a pip out: a low gate or rail stops no one.
##
## Pips bonk on their feet as on the ground (pip_contact.gd). A pip in the air never does: it goes through its friend, lands on its
## head, or comes down beside it and is eased out (_ease), and only once the two stand clear is the bonk back ("through").
##
## All whole numbers and ticks, decided in the simulation (core/journey/simulation.gd calls move() and
## settle()), so live play, a memory, a retry and a replay agree. A press is one recorded tick (RECORD_KEY). What the friend's
## body or head made of a live pip's tick is kept with its turn (sim._cuts), so its replay goes just as far without the friend there.
##
## A pip's state gains, only while it needs them:
##   "air": [tick, base, vx, vz, rest x, rest z, buffered press, lock, grace]: height = base + rise(tick), v in tenths of a cm a
##          tick, rest the tenths left over; lock counts the ticks a step off an edge ignores the edge it left, grace those in
##          which a press still jumps off it. surface_id is "" in flight.
##          Off a car (a platform's deck: a wagon, a raft) three more, [..., platform, x, z]: where its corner was last
##          tick. The pip goes as far as the car goes each tick, moving, stopped or turned back, so it stays over it.
##   "go": [vx, vz, lean]: its walk's speed (tenths of a cm a tick) and how long it has leaned out over an edge (below 0: just landed).
##   "through": it was in the air and is not clear of its friend's body yet.
##   "onto": the surface_id of the head or small top its flight is steered onto now.
##   "boosts": [jumps off a flying friend in a row, ticks until a press is clean again, whether the last one was]: only from a press
##          in the air or on a flying friend's head until it lands on anything else (see "Off a friend in the air").
##   surface_id "on:<id>": standing on a solid's or an obstacle's top, or "on:p0"/"on:p1" on that pip's head
##          with "off": [dx, dz] from its middle, carried wherever that pip goes.
const HopPath = preload("res://core/physical/hop_path.gd")
const Navigation = preload("res://core/cooperative/navigation.gd")
const Solid = preload("res://core/solid_footprint.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const KEY := "gravity"
## The input and the record's optional header: the presses' ticks, increasing, joined by ",".
const PRESS := "jump"
const RECORD_KEY := "jumps"
## Presses closer than this are one press, which bounds the header.
const PRESS_GAP_TICKS := 6
## The stone hop's own numbers (stone_hops.gd FEEL height, and a 40 cm gap's flight), which `percent` stretches.
const HOP_CM := 20
const HOP_TICKS := HopPath.AIR_BASE_TICKS + 40 * HopPath.AIR_TICKS_PER_M / 100
## The shares (percent) of that flight a pip goes up and comes down in.
const UP_SHARE := 36
const FALL_SHARE := 38
## Tenths of a cm a tick: as fast as a walk, in the air too, so a running jump keeps its speed.
const SPEED := 80
## A walk's first step and what each next one adds; what is left after a tick without the stick.
const START_SPEED := 50
const GAIN := 20
const BRAKE := 40
## How much the stick turns a flight each tick, and what it loses when the stick lets go.
const STEER := 12
const DRIFT := 8
## The most a late press makes up a tick for the height it is behind (cm).
const CATCH_UP_CM := 18
## A press this many ticks before landing jumps again at once, and this many after an edge still jumps off it.
const BUFFER_TICKS := 6
const GRACE_TICKS := 5
const LOCK_TICKS := 4
## How long the stick is held out over a small top's or a head's edge before the pip goes over it, what a landing adds, and a floor's.
const LEAN_TICKS := 8
const LAND_LEAN := 6
const FLOOR_LEAN := 4
const BODY := Solid.BODY_CM
const STEP := Navigation.STEP_CM
## A pip's head: how high over its feet, how far from its middle another pip stands on it, and from how far one coming down lands on it.
const HEAD_CM := 84
const HEAD_REACH_CM := 22
const HEAD_CATCH_CM := 40
## A friend's head as its mark is drawn (half as wide), and how wide a top still is a thing with an edge to show, not a floor.
const HEAD_MARK_CM := 30
const THING_CM := 180
## Left alone, it comes this much (cm a tick) nearer the middle of the head.
const SETTLE_CM := 2
## _guide: how far past a head, or a small top's edge, a flight may point and still be steered onto it, by how much a tick, and
## how far in from a top's edge it aims. A top narrower than GUIDE_WIDE_CM (a pot, a post) steers nothing: a pip only stands on it
## when it comes down on it by itself.
const GUIDE_HEAD_CM := 70
const GUIDE_TOP_CM := 32
const GUIDE_WIDE_CM := 32
const GUIDE := 16
const GUIDE_IN_CM := 14
## A press points straight at a friend when its head is at most AT_CM beside the way it goes, and AT_SHARE (percent) of how far off it is.
const AT_CM := 36
const AT_SHARE := 70
## How much quicker (tenths) than evenly a steered flight goes at each moment: it covers most of its way early and eases in.
const EASE_IN := 14
## Let go this near a head (cm), a jump at it still gets there: about where one let go at full speed drifts to, and is drawn on from.
const LET_GO_CM := 115
## How far ahead of a walking friend a jump at it aims at most (cm).
const LEAD_CM := 60
## The mark on a floor: how far in from an edge or a side its middle keeps (cm), and how near one matters.
const MARK_IN_CM := 30
const MARK_ROOM_CM := 60
## A pip is eased out of its friend's body this far a tick (cm).
const EASE_CM := 5
## Feet this far over the other pip's are over its head, not at its body.
const OVER_CM := HEAD_CM - STEP
## How far off its own turn's tick (either way) the friend's replay still comes down on the live pip's head.
const HEAD_TICKS := 12
## Off a friend in the air, the skilled jump: only this many ticks either side of the top of the friend's flight, only with a press that
## has no other in the CLEAN_TICKS before it (a mashed button never does it), and only so many in a row.
const TOP_TICKS := 4
const CLEAN_TICKS := 30
const BOOSTS_IN_A_ROW := 2
## What a pip keeps as it steps aside.
const KEPT: Array[String] = ["air", "boosts", "go", "through"]
## Not in the air (flights()).
const STANDS := -1000
## How far past a prop's edge a pip's middle still stands on it, and past a floor's edge it is still caught: its own footing, so it
## stands on whatever its feet touch, and one pressed against a side is on top as soon as they clear it.
const TOP_GRIP_CM := BODY
## On a prop's top a pip walks up or down this much (a roof's slope); more is a jump or a float down.
const TOP_STEP_CM := 20
const EDGE_GRIP_CM := BODY
## How far below the lowest floor a pip drifts before its turn ends.
const FALL_CM := 170
const SKY := 1 << 20
## The longest a flight is looked ahead (_meets).
const FAR_TICKS := 70
const ON := "on:"

## The named gravities.
const KINDS := {"low": {"percent": 20, "jump": true}}

## `level`'s gravity, {} for the ground's.
static func of(level: Dictionary) -> Dictionary:
	var value: Variant = level.get(KEY)
	if value is String: return KINDS.get(value, {})
	return value if value is Dictionary and int(value.get("percent", 0)) > 0 else {}

static func on(level: Dictionary) -> bool:
	return level.has(KEY) and not of(level).is_empty()

static func jumps(level: Dictionary) -> bool:
	return on(level) and bool(of(level).get("jump", false))

## `ticks` of a throw's flight under `level`'s gravity: the same arc, longer by the square root of the gravity's share.
static func slowed(level: Dictionary, ticks: int) -> int:
	if not on(level): return ticks
	var root := 1
	while (root + 1) * (root + 1) <= int(of(level).percent) * 100: root += 1
	return ticks * 100 / root

## What a level's flights and tops are worked out from, once per reset ({} without the field).
static func plan(level: Dictionary, stage: Dictionary, solids: Array) -> Dictionary:
	if not jumps(level): return {}
	var percent := int(of(level).percent)
	var heights: Dictionary = {}
	var floors: Array = []
	var lowest := SKY
	for island: Dictionary in level.get("islands", []):
		heights[str(island.id)] = int(island.height_cm)
		floors.append({"id": str(island.id), "rect": island.rect_cm, "top": int(island.height_cm)})
		lowest = mini(lowest, int(island.height_cm))
	var stops: Dictionary = {}
	var walled: Dictionary = {}
	# Every top a jump may come down on, wherever this turn's world has it (longest_ticks): a platform at its lowest, over all its way.
	var landings: Array = floors.duplicate()
	for platform: Dictionary in stage.get("platforms", []):
		var sweep: Dictionary = {}
		for id: Variant in platform.stops:
			stops[str(id)] = sweep
			if bool(platform.get("solid", false)): walled[str(id)] = true
	var decks: Array = []
	var bridges: Array = []
	for bridge: Dictionary in level.get("bridges", []):
		var top := {"id": str(bridge.id), "rect": bridge.rect_cm, "top": int(bridge.height_cm)}
		if not stops.has(top.id):
			bridges.append(top)
			landings.append(top)
			continue
		var sweep: Dictionary = stops[top.id]
		if sweep.is_empty():
			sweep.merge({"rect": top.rect, "top": top.top, "high": top.top})
			landings.append(sweep)
		sweep.rect = [mini(sweep.rect[0], top.rect[0]), mini(sweep.rect[1], top.rect[1]), maxi(sweep.rect[2], top.rect[2]), maxi(sweep.rect[3], top.rect[3])]
		sweep.top = mini(sweep.top, top.top)
		sweep.high = maxi(sweep.high, top.top)
		decks.append(top.merged({"sweep": sweep, "solid": walled.has(top.id)}))
	var boxes: Array = []
	for box: Dictionary in level.get("obstacles", []):
		var stands := box.has("top_cm")
		boxes.append({"id": str(box.id), "rect": box.rect_cm, "stands": stands, "top": int(heights.get(str(box.surface_id), 0)) + int(box.top_cm) if stands else SKY})
	var drums: Array = []
	for solid: Dictionary in solids:
		drums.append({"id": str(solid.id), "rect": _round_rect(int(solid.position_cm[0]), int(solid.position_cm[1]), int(solid.solid.radius_cm)), "x": int(solid.position_cm[0]), "z": int(solid.position_cm[1]), "radius": int(solid.solid.radius_cm), "canopy": bool(solid.solid.get("canopy", false)), "top": int(heights.get(str(solid.get("surface_id", "")), 0)) + Solid.top_cm(solid)})
	_hide_trunks(drums)
	landings.append_array(boxes.filter(func(box: Dictionary) -> bool: return box.stands))
	# What a flight is steered onto (_guide): props, boxes and decks, never a floor or a crossing.
	var tops: Array = boxes.filter(func(box: Dictionary) -> bool: return box.stands)
	tops.append_array(decks.map(func(deck: Dictionary) -> Dictionary: return {"rect": deck.rect, "top": deck.top, "deck": deck.id}))
	for top: Dictionary in tops: _steer_room(top)
	var flight := HOP_TICKS * 100 / percent / 2 * 2
	var up := maxi(1, flight * UP_SHARE / 100)
	var down := maxi(1, flight * FALL_SHARE / 100)
	var highest := lowest
	for landing: Dictionary in landings + drums: highest = maxi(highest, int(landing.get("high", landing.top)))
	var most := HOP_CM * 100 / percent
	var low := {"rise": most, "falls": _falls(most, down, maxi(0, highest - lowest) + most * 3 + HEAD_CM * 2 + FALL_CM), "up": up, "down": down, "ticks": up + down, "floors": floors, "bridges": bridges, "decks": decks, "boxes": boxes, "drums": [], "landings": landings, "tops": tops, "lowest": lowest}
	add_drums(low, drums)
	return low

## Puts round props on a planned level: highest first, so whoever looks for one at a height stops at the first below it.
static func add_drums(low: Dictionary, drums: Array) -> void:
	low.drums.append_array(drums)
	low.drums.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.top > b.top if a.top != b.top else a.x < b.x if a.x != b.x else a.z < b.z)
	for drum: Dictionary in drums:
		if drum.has("hidden"): continue
		var top := {"id": drum.id, "rect": drum.rect, "top": drum.top, "round": true}
		_steer_room(top)
		low.tops.append(top)
		low.landings.append(top)

## What _guide asks of a top first: whether it is "wide" enough to steer onto, its middle ("mid") and how near that a flight has to be
## ("near", cm each way).
static func _steer_room(top: Dictionary) -> void:
	var rect: Array = top.rect
	var size := Vector2i(int(rect[2]) - int(rect[0]), int(rect[3]) - int(rect[1]))
	top["wide"] = mini(size.x, size.y) >= GUIDE_WIDE_CM
	top["mid"] = Vector2i(int(rect[0]) + int(rect[2]), int(rect[1]) + int(rect[3])) / 2
	top["near"] = size + Vector2i.ONE * SPEED * 3

static func _round_rect(x: int, z: int, radius: int) -> Array: return [x - radius, z - radius, x + radius, z + radius]

## A trunk or post inside its own crown is "hidden": a pip that came down on it would stand inside the leaves. The crown is "under" (cm)
## from its top on.
static func _hide_trunks(drums: Array) -> void:
	for crown: Dictionary in drums:
		if not crown.canopy: continue
		var below: Dictionary = {}
		for drum: Dictionary in drums:
			if int(drum.top) >= int(crown.top) or Vector2i(drum.x - crown.x, drum.z - crown.z).length_squared() > int(crown.radius) * int(crown.radius): continue
			if below.is_empty() or int(drum.top) > int(below.top): below = drum
		if below.is_empty() or int(below.radius) >= int(crown.radius): continue
		below["hidden"] = true
		crown["under"] = int(below.top)

## How far over its take-off a pip is `tick` ticks into a flight (below it, past the end): most of the way up at once, slowing to
## a hang at the top, then a fall like any other.
static func rise(low: Dictionary, tick: int) -> int:
	var most := int(low.rise)
	var up := int(low.up)
	if tick >= up: return most - most * (tick - up) * (tick - up) / (int(low.down) * int(low.down))
	var left := up - tick
	return most - most * left * left * left / (up * up * up)

## The furthest across a jump lands, in cm, on something `up` cm over its take-off (below it: negative); -1 when that
## is over the jump's height. No flight goes further (tests/test_low_gravity.gd measures it); the edges' grip is in it.
static func reach_cm(low: Dictionary, up: int, carried: int = 0) -> int:
	if up > int(low.rise): return -1
	return (int(low.up) + _fall_ticks(low, int(low.rise) - up)) * (SPEED + carried * 10) / 10 + TOP_GRIP_CM * 2

## One tick of `slot`'s pip.
static func move(sim: RefCounted, frame: Dictionary, slot: String) -> void:
	var player: Dictionary = sim._players[slot]
	var pressed := frame.has(PRESS)
	if player.has("boosts"): player.boosts[1] = maxi(0, int(player.boosts[1]) - 1)
	if pressed and (player.has("air") or _on_flier(sim, slot)):
		var boosts: Array = player.get("boosts", [0, 0, true])
		player["boosts"] = [boosts[0], CLEAN_TICKS, int(boosts[1]) == 0]
	if player.has("air"):
		if pressed and int(player.air[8]) > 0 and _may_leap(sim, slot): _leap_late(sim, slot, _aim(frame))
		elif pressed: player.air[6] = BUFFER_TICKS + 1
		_fly(sim, frame, slot)
	elif pressed and _may_leap(sim, slot):
		_leap(sim, slot, _aim(frame))
		_fly(sim, frame, slot)
	elif str(player.surface_id).begins_with(ON):
		_walk_top(sim, frame, slot)
		_keep_cut(sim, slot)
	else:
		if pressed: sim._events.append(("jump_late:" if may_jump(sim, slot) else "jump_full:") + slot)
		_walk(sim, frame, slot)

## Both hands are for the jump, as on a ladder or a stone: a pip carrying something puts it down or throws it first.
static func may_jump(sim: RefCounted, slot: String) -> bool:
	return sim._drowned.is_empty() and not sim.holds_item(slot)

## Whether the turn may be over before a jump from here comes down: no turn ends in the air.
static func jump_late(sim: RefCounted, slot: String) -> bool:
	return _runs_out(sim, slot, int(sim._low.ticks)) or slot == sim.active_slot and _runs_out(sim, slot, longest_ticks(sim, slot))

static func _refused_key(tick: int) -> String:
	return "refused:%d" % tick

## Whether a press leaps now. The friend's replay is refused where its own turn was, whatever moved since.
static func _may_leap(sim: RefCounted, slot: String) -> bool:
	if not may_jump(sim, slot): return false
	var lives: bool = slot == sim.active_slot
	if not jump_late(sim, slot) and (not _on_flier(sim, slot) or _boosts(sim, slot)) and (lives or not sim._friend_cuts.has(_refused_key(sim.handoff_tick + sim.tick))): return true
	if lives: sim._cuts[_refused_key(sim.tick)] = true
	return false

# --- Off a friend in the air ---
# A friend who stands is a step like any other. One in the air is a step only at the top of its flight, for a clean press, twice in
# a row; any other press does nothing, and the pip rides on.

## How far into its flight each pip is, STANDS on its feet: taken as the tick begins (places()), so it makes no difference whose pip moves first.
static func flights(sim: RefCounted) -> Dictionary:
	var found: Dictionary = {}
	for slot: String in ["p0", "p1"]: found[slot] = int(sim._players[slot].get("air", [STANDS])[0])
	return found

## Whether `slot`'s pip is on the head of a friend who is off the ground, or about to be.
static func _on_flier(sim: RefCounted, slot: String) -> bool:
	return str(sim._players[slot].surface_id) == ON + sim._other(slot) and _flies(sim, sim._other(slot))

static func _flies(sim: RefCounted, slot: String) -> bool:
	return _flight(sim, slot) > STANDS

## How far into its flight `slot`'s pip was as the tick began.
static func _flight(sim: RefCounted, slot: String) -> int:
	return int(sim._low_was.get("flights", {}).get(slot, STANDS))

static func _boosts(sim: RefCounted, slot: String) -> bool:
	var boosts: Array = sim._players[slot].get("boosts", [0, 0, false])
	return bool(boosts[2]) and int(boosts[0]) < BOOSTS_IN_A_ROW and absi(_flight(sim, sim._other(slot)) - int(sim._low.up)) <= TOP_TICKS

## `made`, the pip `player` is now, still on the count it was on.
static func _counting(player: Dictionary, made: Dictionary) -> Dictionary:
	if player.has("boosts"): made["boosts"] = player.boosts
	return made

## The ticks from a press here to the latest landing its jump can have: on the lowest top the stick can still take it to.
## In the air, from what it is about to come down on.
static func longest_ticks(sim: RefCounted, slot: String) -> int:
	var low: Dictionary = sim._low
	var at := actual(sim, slot)
	if flying(sim._players[slot]):
		var below: Variant = _ground(sim, slot, at, _under(sim, slot, Vector2i(at.x, at.z), -SKY, at.y, true), true)
		if int(sim._players[slot].air[8]) > 0: at.y = int(sim._players[slot].air[1]) + int(low.rise)
		elif below != null: at.y = below
	var here := Vector2i(at.x, at.z)
	var island: Dictionary = {}
	for floor: Dictionary in low.floors:
		if int(floor.top) <= at.y and _apart(here, floor.rect) == 0 and (island.is_empty() or int(floor.top) > int(island.top)): island = floor
	var lowest := at.y
	var carried := _carried_cm(sim, slot)
	for landing: Dictionary in low.landings:
		if int(landing.top) < lowest and _reaches(low, here, at.y, landing, island, carried): lowest = int(landing.top)
	return int(low.up) + _fall_ticks(low, int(low.rise) + at.y - lowest)

## Whether a jump from `here`, `height` cm up, may come down on `landing`. One lower than the `island` under it is met only
## past the island's edge, and only where the jump is over that edge before it is back down on the island.
static func _reaches(low: Dictionary, here: Vector2i, height: int, landing: Dictionary, island: Dictionary, carried: int) -> bool:
	var reach := reach_cm(low, int(landing.top) - height, carried)
	var rect: Array = landing.rect
	if island.is_empty() or int(landing.top) >= int(island.top): return _apart(here, rect) <= reach * reach
	var own: Array = island.rect
	var edge := mini(mini(here.x - int(own[0]), int(own[2]) - here.x), mini(here.y - int(own[1]), int(own[3]) - here.y))
	if edge > reach_cm(low, int(island.top) - height, carried): return false
	for axis in range(2):
		var before := rect.duplicate()
		before[axis + 2] = mini(int(rect[axis + 2]), int(own[axis]))
		var past := rect.duplicate()
		past[axis] = maxi(int(rect[axis]), int(own[axis + 2]))
		for side: Array in [before, past]:
			if int(side[axis]) < int(side[axis + 2]) and _apart(here, side) <= reach * reach: return true
	return false

## Whether `slot`'s own turn has `ticks` or less to go (the friend's replay is further into its own).
static func _runs_out(sim: RefCounted, slot: String, ticks: int) -> bool:
	return sim.duration_limit() - sim.tick - (0 if slot == sim.active_slot else sim.handoff_tick) <= ticks

## The ticks a pip that floats off something takes to come `drop` cm down: counted once a level ("falls"), as every top is asked about.
static func _fall_ticks(low: Dictionary, drop: int) -> int:
	var falls: PackedInt32Array = low.falls
	return falls[clampi(drop, 0, falls.size() - 1)]

static func _falls(most: int, down: int, deepest: int) -> PackedInt32Array:
	var falls := PackedInt32Array()
	var ticks := 1
	for drop in range(deepest + 1):
		while most * ticks * ticks / (down * down) < drop: ticks += 1
		falls.append(ticks)
	return falls

static func flying(player: Dictionary) -> bool:
	return player.has("air")

static func aloft(player: Dictionary) -> bool:
	return str(player.surface_id).is_empty() or str(player.surface_id).begins_with(ON)

## Where `slot`'s pip is, [x, height, z]: on a deck under way, where the deck has it.
static func actual(sim: RefCounted, slot: String) -> Vector3i:
	var player: Dictionary = sim._players[slot]
	return Vector3i(int(player.x), int(player.height), int(player.z)) + _deck_off(sim, str(player.surface_id))

static func _deck_off(sim: RefCounted, surface: String) -> Vector3i:
	if not sim._stops.has(surface): return Vector3i.ZERO
	var entry: Array = sim._platforms[int(sim._stops[surface])]
	for stop: Dictionary in entry[1]:
		if str(stop.id) != surface: continue
		var deck: Array = sim._deck_now(entry, stop)
		var corner: Array = sim._corner(stop)
		return Vector3i(int(deck[0]) - int(corner[0]), int(deck[2]) - int(corner[2]), int(deck[1]) - int(corner[1]))
	return Vector3i.ZERO

## `slot`'s pip leaves what it stands on, the way the stick points, or on the way it runs with the stick let go: its flight begins
## this tick.
static func _leap(sim: RefCounted, slot: String, aim: Vector2i) -> void:
	var player: Dictionary = sim._players[slot]
	var ride := _ride(sim, slot)
	var at := actual(sim, slot)
	var go: Array = player.get("go", [0, 0, 0])
	var speed := aim if aim != Vector2i.ZERO else Vector2i(int(go[0]), int(go[1]))
	var on_friend: bool = str(player.surface_id) == ON + sim._other(slot)
	if _on_flier(sim, slot):
		player.boosts[0] = int(player.boosts[0]) + 1
		sim._events.append("boosted:" + slot)
	else: player.erase("boosts")
	sim._players[slot] = _counting(player, {"x": at.x, "z": at.z, "height": at.y, "surface_id": "", "through": 1, "air": [0, at.y, speed.x, speed.y, 0, 0, 0, 0, 0] + ride})
	if not on_friend: _set_onto(sim, slot, Vector2i(int(go[0]), int(go[1])))
	sim._events.append_array(["jump:" + slot, "leapt:" + slot])

## A press just after it walked off an edge: the jump it would have been from there, as far along by now, so it gets no further.
static func _leap_late(sim: RefCounted, slot: String, aim: Vector2i) -> void:
	var player: Dictionary = sim._players[slot]
	var air: Array = player.air
	air[1] = int(air[1]) + int(sim._low.rise)
	air[0] = GRACE_TICKS - int(air[8])
	air[8] = 0
	if aim != Vector2i.ZERO:
		air[2] = aim.x
		air[3] = aim.y
	player.erase("boosts")
	sim._events.append_array(["jump:" + slot, "leapt:" + slot])

## The car (a platform's deck) that `slot`'s pip stands on, or its friend does under it, as the last three of its "air":
## [platform, x, z] where that deck's corner is, so the flight goes wherever the car goes; [] off anything else.
static func _ride(sim: RefCounted, slot: String) -> Array:
	var on := str(sim._players[slot].surface_id)
	if on.begins_with(ON): on = str(sim._players[sim._other(slot)].surface_id) if on == ON + sim._other(slot) else ""
	if not sim._stops.has(on): return []
	var index := int(sim._stops[on])
	if sim._platforms[index][0].has("pivot_cm"): return [] # A swing span turns: there is no one way it goes.
	var at := _corner_now(sim, index)
	return [index, at.x, at.y]

## The most the car `slot`'s pip stands on, or jumped from, takes it across in a tick, cm: 0 off any car.
static func _carried_cm(sim: RefCounted, slot: String) -> int:
	var air: Array = sim._players[slot].get("air", [])
	var ride: Array = air.slice(9) if air.size() > 9 else _ride(sim, slot)
	if ride.is_empty(): return 0
	var entry: Array = sim._platforms[int(ride[0])]
	var pace := PiecesRules.RIM_CM_A_SECOND if entry[0].has("rim") else int(entry[0].get("pace_cm", 0))
	if pace <= 0: pace = PiecesRules.LIFT_CM_A_SECOND if bool(entry[2]) else PiecesRules.RAFT_CM_A_SECOND
	return ceili(float(pace) / PiecesRules.TICKS_A_SECOND)

## Where the deck of platform `index` has its corner this tick, [x, z] cm.
static func _corner_now(sim: RefCounted, index: int) -> Vector2i:
	var entry: Array = sim._platforms[index]
	for stop: Dictionary in entry[1]:
		if not bool(sim._routes.get(stop.id, false)): continue
		var at: Array = sim._deck_now(entry, stop)
		return Vector2i(int(at[0]), int(at[1]))
	return Vector2i.ZERO

static func _aim(frame: Dictionary) -> Vector2i:
	var direction := Vector2(float(frame.x), float(frame.z)).limit_length(100.0)
	return Vector2i(roundi(direction.x * SPEED / 100.0), roundi(direction.y * SPEED / 100.0))

## `speed` a tick nearer to `aim`, by `most` at most, tenths of a cm.
static func _nearer(speed: Vector2i, aim: Vector2i, most: int) -> Vector2i:
	var left := Vector2(aim - speed)
	return aim if left.length_squared() <= most * most else speed + Vector2i((left.normalized() * most).round())

static func _fly(sim: RefCounted, frame: Dictionary, slot: String) -> void:
	var low: Dictionary = sim._low
	var player: Dictionary = sim._players[slot]
	var air: Array = player.air
	air[0] = int(air[0]) + 1
	air[6] = maxi(0, int(air[6]) - 1)
	air[8] = maxi(0, int(air[8]) - 1)
	var tick := int(air[0])
	var aim := _aim(frame)
	var lock := int(air[7])
	# A flight set onto a head at the press left at a speed of its own (_set_onto), whatever the stick does now.
	var guided := tick == 1 and player.has("onto")
	if lock > 0: air[7] = lock - 1
	else:
		var speed := Vector2i(int(air[2]), int(air[3]))
		var guide := _guide(sim, slot, aim)
		guided = guided or not guide.is_empty() and bool(guide[1])
		speed = _nearer(speed, aim if guide.is_empty() else guide[0], GUIDE if not guide.is_empty() else STEER if aim != Vector2i.ZERO else DRIFT)
		air[2] = speed.x
		air[3] = speed.y
	# What its feet are over: never more than the flight rises to, so every side they pass is a top they land on (below).
	# A step off an edge is over that edge until the lock runs out.
	var most := int(air[1]) + int(low.rise)
	var clear := mini(int(player.height) if lock == 0 else most, most - STEP)
	# How far the car it jumped from went this tick, whether it rolls on, stops or turns back.
	var along := Vector2i.ZERO
	if air.size() > 9:
		var now := _corner_now(sim, int(air[9]))
		along = now - Vector2i(int(air[10]), int(air[11]))
		air[10] = now.x
		air[11] = now.y
	var was := Vector2i(int(player.x), int(player.z))
	var cut := _cut(sim, slot, 6)
	if cut.is_empty():
		var across := Vector2i(int(air[2]) + int(air[4]), int(air[3]) + int(air[5])) + along * 10
		var whole := Vector2i(across.x / 10, across.y / 10)
		air[4] = across.x - whole.x * 10
		air[5] = across.y - whole.y * 10
		if not _slide(sim, slot, whole, clear):
			# Against a side it keeps the speed along it, and the speed into it only while the stick asks for it: over the top it goes on.
			for axis in range(2):
				var unit := Vector2i.ZERO
				unit[axis] = signi(whole[axis])
				if signi(aim[axis]) != unit[axis] and not _open(sim, slot, unit, clear): air[2 + axis] = 0
	else:
		# As far as its own turn went, where its friend's head drew it on.
		player.x = was.x + int(cut[0])
		player.z = was.y + int(cut[1])
		for index in range(4): air[2 + index] = int(cut[2 + index])
	sim._low_was["aims"][slot] = aim if cut.is_empty() else _speed(air)
	if guided and slot == sim.active_slot: sim._cuts[sim.tick] = [int(player.x) - was.x, int(player.z) - was.y] + air.slice(2, 6)
	var from := int(player.height)
	var to := int(air[1]) + rise(low, tick)
	if tick <= int(low.up):
		player.height = mini(to, from + CATCH_UP_CM)
		return
	player.height = to
	# While it is locked it comes down only on what it nears, never on the floor it leaves; as the lock runs out, on
	# whatever it was stopped over.
	var found := _under(sim, slot, Vector2i(int(player.x), int(player.z)), to, most if lock > 0 else mini(from + STEP, most), true, was if lock > 1 else null, along)
	if not found.is_empty(): _land(sim, slot, found)
	elif to < int(low.lowest) - FALL_CM: sim._lose_footing(slot, "")

## A jump that starts straight at a friend within reach is one onto its head: "onto" from the first tick, as fast as it gets there
## as it comes down, or as it `ran` and slowing. Only for the live pip, so _fly keeps the flight's first tick for its replay (_cut).
static func _set_onto(sim: RefCounted, slot: String, ran: Vector2i) -> void:
	var head := _head_ahead(sim, slot)
	if head.is_empty() or _flies(sim, sim._other(slot)): return
	var player: Dictionary = sim._players[slot]
	var speed := _speed(player.air)
	var here := Vector2i(int(player.x), int(player.z))
	var way: Vector2i = head[0] - here
	var along := speed.x * way.x + speed.y * way.y
	var beside := absi(speed.x * way.y - speed.y * way.x)
	if along <= 0 or beside * 100 > along * AT_SHARE or beside > AT_CM * Vector2(speed).length() or way.length() * 10 > SPEED * int(head[1]): return
	player["onto"] = ON + sim._other(slot)
	var needs := _speed_to(here, head[0], head[1])
	speed = ran if ran.x * needs.x + ran.y * needs.y > needs.length_squared() else needs
	player.air[2] = speed.x
	player.air[3] = speed.y

## The live pip's friend's head, where it will be when this flight comes down on it, and the ticks until then: [[x, z], ticks]; [] when
## it can't land on one.
static func _head_ahead(sim: RefCounted, slot: String) -> Array:
	var other: String = sim._other(slot)
	if slot != sim.active_slot or sim.holds_item(slot) or str(sim._players[other].surface_id) == ON + slot: return []
	var head := actual(sim, other)
	var left := _ticks_to(sim._low, sim._players[slot].air, head.y + HEAD_CM)
	if left <= 0: return []
	var walks: Array = sim._players[other].get("go", [0, 0])
	return [Vector2i(head.x, head.z) + Vector2i((Vector2(int(walks[0]), int(walks[1])) * left / 10.0).limit_length(LEAD_CM)), left]

## The speed that brings a flight down in the middle of its friend's head, or inside a small top's edge, when it would come down a
## little beside it: [tenths of a cm a tick, whether it is the head], [] when it lands well as it is, or steers away. Never over
## SPEED, so nothing is reached that a jump could not reach. The friend's replay is drawn to a head only as its own turn was (_cut).
static func _guide(sim: RefCounted, slot: String, aim: Vector2i) -> Array:
	var low: Dictionary = sim._low
	var player: Dictionary = sim._players[slot]
	var air: Array = player.air
	var here := Vector2i(int(player.x), int(player.z))
	var speed := _speed(air)
	var onto := str(player.get("onto", ""))
	player.erase("onto")
	var head := _head_ahead(sim, slot)
	if not head.is_empty():
		var id: String = ON + sim._other(slot)
		if onto == id and not _flies(sim, sim._other(slot)) and _still_at(here, aim, head[0], head[1]) or _points_at(here, speed, aim, head[0], head[1], GUIDE_HEAD_CM):
			player["onto"] = id
			return [_speed_to(here, head[0], head[1]), true]
		# Let go over it or just past it, the pip stops as short as it can, and only that: nothing brings it back.
		if aim == Vector2i.ZERO and speed != Vector2i.ZERO and (here + speed * int(Vector2(speed).length()) / GUIDE / 20).distance_squared_to(head[0]) <= HEAD_CATCH_CM * HEAD_CATCH_CM: return [Vector2i.ZERO, true]
	if int(air[0]) < int(low.up) / 2: return []
	var best: Array = []
	var nearest := GUIDE_TOP_CM * GUIDE_TOP_CM + 1
	for top: Dictionary in low.tops:
		if not top.wide: continue
		var off := Vector2i.ZERO
		var height := int(top.top)
		if top.has("deck"):
			if not bool(sim._routes.get(top.deck, false)): continue
			var moved := _deck_off(sim, top.deck)
			off = Vector2i(moved.x, moved.z)
			height += moved.y
		var away: Vector2i = here - off - top.mid
		var near: Vector2i = top.near
		if absi(away.x) > near.x or absi(away.y) > near.y or height > int(air[1]) + int(low.rise): continue
		var rect: Array = top.rect
		var left := _ticks_to(low, air, height)
		if left <= 0: continue
		var end := _comes_to(here, speed, aim, left) - off
		var past := _apart(end, rect)
		# It lands on something as it is: leave it be.
		if past == 0:
			player.erase("onto")
			return []
		if past >= nearest: continue
		var inside := mini(GUIDE_IN_CM, mini(int(rect[2]) - int(rect[0]), int(rect[3]) - int(rect[1])) / 2)
		var spot := Vector2i(clampi(end.x, int(rect[0]) + inside, int(rect[2]) - inside), clampi(end.y, int(rect[1]) + inside, int(rect[3]) - inside)) + off
		if not _points_at(here, speed, aim, spot, left, GUIDE_TOP_CM + GUIDE_IN_CM * 2): continue
		nearest = past
		best = [_speed_to(here, spot, left), false]
		if top.has("id"): player["onto"] = ON + str(top.id)
	return best

## The ticks a flight has left until its feet are down at `height`, 0 when it is past that or never gets there.
static func _ticks_to(low: Dictionary, air: Array, height: int) -> int:
	var tick := int(air[0])
	if height > int(air[1]) + int(low.rise) or int(air[1]) + rise(low, tick) < height and tick > int(low.up): return 0
	return maxi(1, int(low.up) + _fall_ticks(low, int(air[1]) + int(low.rise) - height) - tick)

## Where a flight at `speed` is in `left` ticks, with the stick held as it is: turning to its `aim`, or slowing to a stop with it let go.
static func _comes_to(here: Vector2i, speed: Vector2i, aim: Vector2i, left: int) -> Vector2i:
	var turns := Vector2(aim - speed)
	var ticks := turns.length() / (STEER if aim != Vector2i.ZERO else DRIFT)
	if ticks < left: return here + Vector2i(((Vector2(aim) * left - turns * ticks / 2.0) / 10.0).round())
	return here + Vector2i(((Vector2(speed) * left + turns / ticks * left * left / 2.0) / 10.0).round())

## Whether a flight `left` ticks from its landing comes down within `wide` cm of `spot`, and goes toward it: by the stick, or by its own
## speed with the stick let go. So nothing turns it back.
static func _points_at(here: Vector2i, speed: Vector2i, aim: Vector2i, spot: Vector2i, left: int, wide: int) -> bool:
	var way := spot - here
	var goes := aim if aim != Vector2i.ZERO else speed
	return goes.x * way.x + goes.y * way.y > 0 and _comes_to(here, speed, aim, left).distance_squared_to(spot) <= wide * wide

## Whether a flight already on its way onto a head stays so: it can still get there, and the stick doesn't point elsewhere (over
## the head, where any way is away from it, that no longer counts), or is let go no further off than LET_GO_CM.
static func _still_at(here: Vector2i, aim: Vector2i, spot: Vector2i, left: int) -> bool:
	var way := Vector2(spot - here)
	if way.length() > SPEED * left / 10.0 + HEAD_CATCH_CM: return false
	if aim == Vector2i.ZERO: return way.length() <= LET_GO_CM
	return way.length() <= HEAD_REACH_CM or Vector2(aim).normalized().dot(way.normalized()) >= 0.5

## The speed now that is over `spot` in `left` ticks: quicker at first, easing in.
static func _speed_to(here: Vector2i, spot: Vector2i, left: int) -> Vector2i:
	return Vector2i((Vector2(spot - here) * (EASE_IN if left > 2 else 10) / left).limit_length(SPEED).round())

# --- Two pips ---

## Whether the pips' bodies are at one height, neither standing on the other's head.
static func abreast(sim: RefCounted) -> bool:
	for slot: String in ["p0", "p1"]:
		if str(sim._players[slot].surface_id) == ON + sim._other(slot): return false
	return absi(actual(sim, "p0").y - actual(sim, "p1").y) < OVER_CM

## Whether the pips go through each other now: one is in the air, or came down and is not clear of the other yet.
static func passing(sim: RefCounted) -> bool:
	return sim._low_passes or ["p0", "p1"].any(func(slot: String) -> bool: return flying(sim._players[slot]) or sim._players[slot].has("through"))

static func _apart_cm2(sim: RefCounted) -> int:
	var gap := actual(sim, "p0") - actual(sim, "p1")
	return gap.x * gap.x + gap.z * gap.z

## The live pip's turn keeps what a bonk on a prop made of its tick ([x, z] it went, then its "go", or its speed and 0 if that took
## it off), so that turn's replay goes just as far, and on from there alike.
static func _keep_cut(sim: RefCounted, slot: String) -> void:
	if not _bumped(sim, slot): return
	var player: Dictionary = sim._players[slot]
	var went: Vector3i = actual(sim, slot) - sim._low_was[slot]
	sim._cuts[sim.tick] = [went.x, went.z] + (player.air.slice(2, 4) + [0] if player.has("air") else player.get("go", [0, 0, 0]))

## Whether `slot`'s is the live pip, and its friend's body was in its way on a prop this tick.
static func _bumped(sim: RefCounted, slot: String) -> bool:
	return sim._low_bumped and slot == sim.active_slot

## What the friend's own turn made of this tick, `size` numbers (a flight's 6, a prop's 5), [] when it went by its stick alone.
static func _cut(sim: RefCounted, slot: String, size: int) -> Array:
	if slot == sim.active_slot or sim._friend_cuts.is_empty(): return []
	var cut: Variant = sim._friend_cuts.get(sim.handoff_tick + sim.tick)
	return cut if cut is Array and cut.size() == size else []

static func _head_key(tick: int) -> String:
	return "head:%d" % tick

static func _ease_key(tick: int) -> String:
	return "ease:%d" % tick

## Whether `slot`'s pip may come down on the other's head: the friend's replay only where its own turn did (about then), so a
## live pip in its way sends the rest of it nowhere else.
static func _lands_on_you(sim: RefCounted, slot: String) -> bool:
	if not sim._bonks or slot == sim.active_slot: return true
	var now: int = sim.handoff_tick + sim.tick
	return range(now - HEAD_TICKS, now + HEAD_TICKS + 1).any(func(tick: int) -> bool: return sim._friend_cuts.has(_head_key(tick)))

## A pip that was in the air, or whose friend was, and is inside its friend's body now: the live pip is eased out of it to the nearest
## free side, a little each tick, on top of its own way. In the air never more than a flight's own speed, on its feet never off what
## it stands on; where nothing is free the two overlap until something is. The replay goes as its own turn went.
static func _ease(sim: RefCounted, slot: String) -> void:
	var player: Dictionary = sim._players[slot]
	if slot != sim.active_slot:
		var kept: Variant = null if sim._friend_cuts.is_empty() else sim._friend_cuts.get(_ease_key(sim.handoff_tick + sim.tick))
		if kept is Array: _nudge(sim, slot, Vector2i(int(kept[0]), int(kept[1])))
	elif sim._bonks and passing(sim) and abreast(sim) and _apart_cm2(sim) < PipContact.BODY_CM * PipContact.BODY_CM and not _goes_up(sim, "p0") and not _goes_up(sim, "p1"):
		var other := actual(sim, sim._other(slot))
		var at := actual(sim, slot)
		var way := Vector2(at.x - other.x, at.z - other.z)
		if way == Vector2.ZERO: way = Vector2.RIGHT if slot == "p1" else Vector2.LEFT
		var out := way.normalized()
		var most := EASE_CM
		if flying(player):
			# Beside the way it flies, unless it comes straight down.
			var speed := Vector2(float(player.air[2]), float(player.air[3]))
			if speed.length() >= SPEED / 4.0:
				var side := speed.normalized().orthogonal()
				out = side if side.dot(way) > 0.0 or side.dot(way) == 0.0 and slot == "p1" else -side
			var went := Vector2(at.x - sim._low_was[slot].x, at.z - sim._low_was[slot].z)
			while most > 0 and (went + out * most).length() > SPEED / 10.0: most -= 1
		if most > 0:
			for turn: Vector2 in [out, out.orthogonal(), -out.orthogonal()]:
				var by := Vector2i((turn * most).round())
				if not _nudge(sim, slot, by): continue
				sim._cuts[_ease_key(sim.tick)] = [by.x, by.y]
				break
	player = sim._players[slot]
	if player.has("through") and not flying(player) and (not abreast(sim) or _apart_cm2(sim) >= PipContact.BODY_CM * PipContact.BODY_CM): player.erase("through")

static func _goes_up(sim: RefCounted, slot: String) -> bool:
	return flying(sim._players[slot]) and int(sim._players[slot].air[0]) <= int(sim._low.up)

## The live pip on a prop, its friend's body come into its own there, slips off to the side.
static func _slip(sim: RefCounted, slot: String) -> void:
	if not sim._bonks or slot != sim.active_slot or not aloft(sim._players[slot]) or passing(sim) or not abreast(sim): return
	var player: Dictionary = sim._players[slot]
	var other := actual(sim, sim._other(slot))
	var way := Vector2(int(player.x) - other.x, int(player.z) - other.z)
	if way.length() >= PipContact.BODY_CM: return
	if way == Vector2.ZERO: way = Vector2.RIGHT if slot == "p1" else Vector2.LEFT
	var out := way.normalized()
	var was := Vector2i(int(player.x), int(player.z))
	sim._bonk("aside", slot)
	sim._low_bumped = true
	_slide(sim, slot, Vector2i((out * minf(PipContact.ASIDE_CM, ceilf(PipContact.BODY_CM - way.length()) + 1.0)).round()), int(player.height) + TOP_STEP_CM - STEP)
	if not _stand(sim, slot, was): _float_off(sim, slot, Vector2i((out * SPEED).round()), 0, 0)
	_keep_cut(sim, slot)

## Moves `slot`'s pip by `by` where it has room for all of it: whether it did.
static func _nudge(sim: RefCounted, slot: String, by: Vector2i) -> bool:
	var player: Dictionary = sim._players[slot]
	var here := Vector2i(int(player.x), int(player.z))
	var feet := int(player.height) + (0 if not aloft(player) else -STEP if flying(player) else TOP_STEP_CM - STEP)
	if _walled(_walls_near(sim, slot, EASE_CM, feet), here, here + by): return false
	if not aloft(player):
		var spot: Dictionary = sim._aside_at(slot, here + by)
		if spot.is_empty(): return false
		for key: String in KEPT:
			if player.has(key): spot[key] = player[key]
		sim._players[slot] = spot
		return true
	if flying(player):
		if not _keeps_under(sim, slot, here, by): return false
	else:
		var under := _under(sim, slot, here + by, int(player.height) - STEP, int(player.height) + STEP, false)
		if under.is_empty() or ON + str(under.id) != str(player.surface_id): return false
	player.x = here.x + by.x
	player.z = here.y + by.y
	return true

## Whether a pip in the air, moved by `by`, comes down on nothing lower than it would have: straight down, and with the speed it has.
static func _keeps_under(sim: RefCounted, slot: String, here: Vector2i, by: Vector2i) -> bool:
	for speed: Vector2i in [Vector2i.ZERO, _speed(sim._players[slot].air)]:
		var was := _meets(sim, slot, here, speed, speed)
		if was.is_empty(): continue
		var now := _meets(sim, slot, here + by, speed, speed)
		if now.is_empty() or int(now.top) < int(was.top) - STEP: return false
	return true

## Moves `slot` by `by` whole cm, one at a time, sliding along what its feet (at `feet`) have not cleared:
## whether it got all the way. On its feet the live pip stops where it meets its friend's body.
static func _slide(sim: RefCounted, slot: String, by: Vector2i, feet: int) -> bool:
	var steps := maxi(absi(by.x), absi(by.y))
	var walls := _walls_near(sim, slot, steps, feet)
	var body: Variant = _body_near(sim, slot, steps)
	var walked := Vector2i.ZERO
	var whole := true
	for index in range(1, steps + 1):
		var next := Vector2i(by.x * index / steps, by.y * index / steps)
		var unit := next - walked
		walked = next
		if body != null:
			var from := Vector2i(int(sim._players[slot].x), int(sim._players[slot].z))
			if PipContact.meets(from, from + unit, by, body):
				if slot == sim.active_slot:
					sim._low_bumped = true
					sim._bonk("into", slot)
					return false
				sim._friend_met = by
		if _shift(sim, slot, unit, walls): continue
		whole = false
		if _round(sim, slot, unit, walls): continue
		if unit.x != 0 and unit.y != 0 and not _shift(sim, slot, Vector2i(unit.x, 0), walls): _shift(sim, slot, Vector2i(0, unit.y), walls)
	return whole

## Where the other pip's body is, when `slot`'s could meet it within `steps` cm; else null.
static func _body_near(sim: RefCounted, slot: String, steps: int) -> Variant:
	if not sim._bonks or passing(sim) or not abreast(sim): return null
	var other := actual(sim, sim._other(slot))
	var at := Vector2i(other.x, other.z)
	var reach := PipContact.BODY_CM + steps
	return at if at.distance_squared_to(Vector2i(int(sim._players[slot].x), int(sim._players[slot].z))) < reach * reach else null

## The sides `feet` have not cleared that `slot`'s pip could meet within `steps` cm: {"rects", "drums"}.
static func _walls_near(sim: RefCounted, slot: String, steps: int, feet: int) -> Dictionary:
	var player: Dictionary = sim._players[slot]
	return _walls(sim, Vector2i(int(player.x), int(player.z)), feet, steps)

static func _walls(sim: RefCounted, at: Vector2i, feet: int, steps: int) -> Dictionary:
	var low: Dictionary = sim._low
	var reach := BODY + steps + 1
	var rects: Array = []
	for list: Array in [low.floors, low.boxes]:
		for wall: Dictionary in list:
			if int(wall.top) > feet + STEP and _apart(at, wall.rect) < 2 * reach * reach: rects.append(wall.rect)
	for deck: Dictionary in low.decks:
		if deck.solid and bool(sim._routes.get(deck.id, false)) and int(deck.top) + _deck_off(sim, deck.id).y > feet + STEP and _apart(at, deck.rect) < 2 * reach * reach: rects.append(deck.rect)
	var drums: Array = []
	for drum: Dictionary in low.drums:
		if int(drum.top) <= feet + STEP: break
		if drum.canopy and feet < int(drum.get("under", SKY)) - STEP: continue
		var span := reach + int(drum.radius)
		if absi(at.x - int(drum.x)) <= span and absi(at.y - int(drum.z)) <= span: drums.append(drum)
	return {"rects": rects, "drums": drums}

static func _open(sim: RefCounted, slot: String, unit: Vector2i, feet: int) -> bool:
	var player: Dictionary = sim._players[slot]
	var from := Vector2i(int(player.x), int(player.z))
	return not _walled(_walls_near(sim, slot, 1, feet), from, from + unit)

static func _shift(sim: RefCounted, slot: String, unit: Vector2i, walls: Dictionary) -> bool:
	var player: Dictionary = sim._players[slot]
	var from := Vector2i(int(player.x), int(player.z))
	if _walled(walls, from, from + unit): return false
	player.x = int(player.x) + unit.x
	player.z = int(player.z) + unit.y
	return true

## A step `unit` that meets a round side goes on along it: whether it did.
static func _round(sim: RefCounted, slot: String, unit: Vector2i, walls: Dictionary) -> bool:
	var player: Dictionary = sim._players[slot]
	var from := Vector2i(int(player.x), int(player.z))
	for drum: Dictionary in walls.drums:
		var middle := Vector2i(int(drum.x), int(drum.z))
		var keep := int(drum.radius) + BODY
		var out := Vector2(from + unit - middle)
		if out.length_squared() >= keep * keep or out == Vector2.ZERO: continue
		var to := middle + Vector2i((out.normalized() * (keep + 0.8)).round())
		if to == from or to.distance_squared_to(from) > 4 or (to - from).x * unit.x + (to - from).y * unit.y < 0 or _walled(walls, from, to): return false
		player.x = to.x
		player.z = to.y
		return true
	return false

## Whether a step to `to` runs into one of `walls` (_walls: a floor's cliff, an obstacle or a solid prop). A pip
## already against one may always step away from it.
static func _walled(walls: Dictionary, from: Vector2i, to: Vector2i) -> bool:
	for rect: Array in walls.rects:
		var after := _apart(to, rect)
		if after < BODY * BODY and after <= _apart(from, rect): return true
	for drum: Dictionary in walls.drums:
		var keep := int(drum.radius) + BODY
		var after := to.distance_squared_to(Vector2i(int(drum.x), int(drum.z)))
		if after < keep * keep and after <= from.distance_squared_to(Vector2i(int(drum.x), int(drum.z))): return true
	return false

static func _apart(point: Vector2i, rect: Array) -> int:
	return point.distance_squared_to(Vector2i(clampi(point.x, int(rect[0]), int(rect[2])), clampi(point.y, int(rect[1]), int(rect[3]))))

## The highest top under `point` between `low_cm` and `high_cm`: {"kind", "id", "top", "rect"?, "off"?}, or {}.
## `grip`: a pip coming down, caught a little past an edge. `was`: where it came from, for only the floors it nears;
## `along`: how far the deck it left took it since, so nearing a deck is reckoned on the deck.
static func _under(sim: RefCounted, slot: String, point: Vector2i, low_cm: int, high_cm: int, grip: bool, was: Variant = null, along: Vector2i = Vector2i.ZERO) -> Dictionary:
	var low: Dictionary = sim._low
	var edge := EDGE_GRIP_CM * EDGE_GRIP_CM if grip else 0
	var best: Dictionary = {}
	for floor: Dictionary in low.floors:
		if _between(floor, low_cm, high_cm, best) and _apart(point, floor.rect) <= edge and _nears(was, point, floor.rect): best = {"kind": "floor", "id": floor.id, "top": int(floor.top), "rect": floor.rect}
	for bridge: Dictionary in low.bridges:
		if _between(bridge, low_cm, high_cm, best) and bool(sim._routes.get(bridge.id, false)) and _apart(point, bridge.rect) <= edge and _nears(was, point, bridge.rect): best = {"kind": "floor", "id": bridge.id, "top": int(bridge.top), "rect": bridge.rect}
	for deck: Dictionary in low.decks:
		if not bool(sim._routes.get(deck.id, false)): continue
		var off := _deck_off(sim, deck.id)
		var top := int(deck.top) + off.y
		# A deck on its way up meets the feet a little early.
		if top < low_cm or top > high_cm + 6 or (not best.is_empty() and top <= int(best.top)): continue
		var slid := Vector2i(off.x, off.z)
		if _apart(point - slid, deck.rect) <= edge and (was == null or _nears(was + along - slid, point - slid, deck.rect)): best = {"kind": "deck", "id": deck.id, "top": top, "rect": deck.rect, "off": off}
	for box: Dictionary in low.boxes:
		if box.stands and _between(box, low_cm, high_cm, best) and _apart(point, box.rect) <= TOP_GRIP_CM * TOP_GRIP_CM: best = {"kind": "top", "id": box.id, "top": int(box.top)}
	for drum: Dictionary in low.drums:
		var top := int(drum.top)
		if top > high_cm: continue
		if top < low_cm or not best.is_empty() and top <= int(best.top): break
		var reach := int(drum.radius) + TOP_GRIP_CM
		if not drum.has("hidden") and point.distance_squared_to(Vector2i(int(drum.x), int(drum.z))) <= reach * reach: best = {"kind": "top", "id": drum.id, "top": int(drum.top)}
	return best

## The first top `slot`'s flight comes down on from `here` at `speed`, the stick held at `aim`: {"kind", "id", "top", "rect", "off", "at": [x, z],
## "left"}, or {}. As the world is now; a side it never gets over holds it as it would.
static func _meets(sim: RefCounted, slot: String, here: Vector2i, speed: Vector2i, aim: Vector2i) -> Dictionary:
	var low: Dictionary = sim._low
	var air: Array = sim._players[slot].air
	var best: Dictionary = {}
	var soonest := SKY
	var fastest := maxi(maxi(absi(speed.x), absi(speed.y)), maxi(absi(aim.x), absi(aim.y)))
	var highest := int(air[1]) + int(low.rise)
	var far := TOP_GRIP_CM + fastest * FAR_TICKS / 10
	var sides: Array = []
	for list: Array in [low.floors, low.boxes]:
		for wall: Dictionary in list: if int(wall.top) > highest + STEP and _within(here, wall.rect, far): sides.append(wall.rect)
	# Where it is in so many ticks: tops as high as each other share it.
	var ends: Dictionary = {}
	for kind: String in ["floors", "bridges", "decks", "boxes", "drums"]:
		for top: Dictionary in low[kind]:
			var off := Vector3i.ZERO
			if kind == "decks": off = _deck_off(sim, top.id)
			elif int(top.top) > highest: continue
			var left := _ticks_to(low, air, int(top.top) + off.y)
			if left <= 0 or left >= soonest: continue
			var slid := Vector2i(off.x, off.z)
			if not _within(here - slid, top.rect, TOP_GRIP_CM + fastest * left / 10 + 1): continue
			if kind == "boxes" and not top.stands or top.has("hidden") or kind in ["bridges", "decks"] and not bool(sim._routes.get(top.id, false)): continue
			if not ends.has(left):
				var held := _comes_to(here, speed, aim, left)
				for side: Array in sides: held = _held(here, held, side)
				ends[left] = held
			var end: Vector2i = ends[left]
			var reach := TOP_GRIP_CM + int(top.get("radius", 0))
			if (end.distance_squared_to(Vector2i(int(top.x), int(top.z))) if kind == "drums" else _apart(end - slid, top.rect)) > reach * reach: continue
			soonest = left
			best = {"kind": "top" if kind in ["boxes", "drums"] else "floor", "id": top.id, "top": int(top.top) + off.y, "rect": top.rect, "off": off, "at": end, "left": left}
	return best

static func _within(at: Vector2i, rect: Array, far: int) -> bool:
	return at.x >= int(rect[0]) - far and at.x <= int(rect[2]) + far and at.y >= int(rect[1]) - far and at.y <= int(rect[3]) + far

## Where a way straight `from` one spot `to` another ends with a side in it: held at the side, on along it.
static func _held(from: Vector2i, to: Vector2i, rect: Array) -> Vector2i:
	var into := -1.0
	var out := 1.0
	var at := -1
	for axis in range(2):
		var low_edge := int(rect[axis]) - BODY
		var high_edge := int(rect[axis + 2]) + BODY
		var way := to[axis] - from[axis]
		if way == 0:
			if from[axis] <= low_edge or from[axis] >= high_edge: return to
			continue
		var enters := float((low_edge if way > 0 else high_edge) - from[axis]) / way
		if enters > into:
			into = enters
			at = axis
		out = minf(out, float((high_edge if way > 0 else low_edge) - from[axis]) / way)
	if at < 0 or into < 0.0 or into >= out: return to
	to[at] = int(rect[at]) - BODY if to[at] > from[at] else int(rect[at + 2]) + BODY
	return to

static func _nears(was: Variant, now: Vector2i, rect: Array) -> bool:
	return was == null or _apart(now, rect) < _apart(was, rect)

static func _between(top: Dictionary, low_cm: int, high_cm: int, best: Dictionary) -> bool:
	return int(top.top) >= low_cm and int(top.top) <= high_cm and (best.is_empty() or int(top.top) > int(best.top))

## Sets `slot`'s pip down on `found` (_under): its whole footprint on a floor, as a pip walks one.
static func _land(sim: RefCounted, slot: String, found: Dictionary) -> void:
	var player: Dictionary = sim._players[slot]
	var air: Array = player.get("air", [])
	var again: bool = not air.is_empty() and int(air[6]) > 0
	var at := Vector2i(int(player.x), int(player.z))
	var landed := {"x": at.x, "z": at.y, "height": int(found.top), "surface_id": ON + str(found.id)}
	if found.kind != "top":
		var off: Vector3i = found.get("off", Vector3i.ZERO)
		var rect: Array = found.rect
		landed = {"x": clampi(at.x - off.x, int(rect[0]) + BODY, int(rect[2]) - BODY), "z": clampi(at.y - off.z, int(rect[1]) + BODY, int(rect[3]) - BODY), "height": int(found.top) - off.y, "surface_id": str(found.id)}
		var spot: Dictionary = sim._footing_near(landed, slot, sim._navigation_cells())
		if not spot.is_empty(): landed = spot
	# It runs on over a floor; on a small top its feet stay put a moment.
	if not air.is_empty(): landed["go"] = [int(air[2]), int(air[3]), 0] if found.kind != "top" else [0, 0, -LAND_LEAN]
	if player.has("through"): landed["through"] = 1
	sim._players[slot] = landed
	sim._events.append("landed:" + slot)
	if again and _may_leap(sim, slot): _leap(sim, slot, Vector2i(int(air[2]), int(air[3])))

## A walk's speed a tick on, from `go` toward the stick's `aim`: in the stick's direction at once, up to speed in three steps, and
## at rest two steps after the stick lets go.
static func _paced(go: Array, aim: Vector2i) -> Vector2i:
	var speed := Vector2i(int(go[0]), int(go[1]))
	if aim == Vector2i.ZERO: return _nearer(speed, aim, BRAKE)
	var along := maxi(0, (speed.x * aim.x + speed.y * aim.y) / maxi(1, roundi(Vector2(aim).length())))
	return Vector2i(Vector2(aim).limit_length(maxi(START_SPEED, along + GAIN)).round())

static func _set_go(sim: RefCounted, slot: String, speed: Vector2i, lean: int) -> void:
	if speed == Vector2i.ZERO and lean == 0: sim._players[slot].erase("go")
	else: sim._players[slot]["go"] = [speed.x, speed.y, lean]

## Walking on a floor: the walk every level has, at the speed this one has reached. Past an edge with something lower to come down on it floats off.
static func _walk(sim: RefCounted, frame: Dictionary, slot: String) -> void:
	var player: Dictionary = sim._players[slot]
	var aim := _aim(frame)
	var go: Array = player.get("go", [0, 0, 0])
	if aim == Vector2i.ZERO and not player.has("go"): return
	var speed := _paced(go, aim)
	var before := Vector2i(int(player.x), int(player.z))
	sim._walk_frame({"x": speed.x * 100.0 / SPEED, "z": speed.y * 100.0 / SPEED}, slot)
	if not sim._drowned.is_empty(): return
	if player.has("through"): sim._players[slot]["through"] = 1
	# Stopped by its friend.
	if (sim._met if slot == sim.active_slot else sim._friend_cuts.get(sim.handoff_tick + sim.tick) is int):
		_set_go(sim, slot, Vector2i.ZERO, 0)
		return
	var lean := _leans_out(sim, slot, before, aim, maxi(0, int(go[2])) + 1)
	if not sim._players[slot].has("air"): _set_go(sim, slot, speed, lean)

## Walking on a prop's top or a friend's head: past its edge the pip steps onto what is level with it, and floats off only when the
## stick is held out there. On a head it takes small steps, and left alone it comes to the middle.
static func _walk_top(sim: RefCounted, frame: Dictionary, slot: String) -> void:
	var player: Dictionary = sim._players[slot]
	var aim := _aim(frame)
	var go: Array = player.get("go", [0, 0, 0])
	var lean := mini(0, int(go[2]) + 1)
	var speed := _paced(go, aim)
	var before := Vector2i(int(player.x), int(player.z))
	var cut := _cut(sim, slot, 5)
	if not cut.is_empty():
		_slide(sim, slot, Vector2i(int(cut[0]), int(cut[1])), int(player.height) + TOP_STEP_CM - STEP)
		if _stand(sim, slot, before): _set_go(sim, slot, Vector2i(int(cut[2]), int(cut[3])), int(cut[4]))
		else: _float_off(sim, slot, Vector2i(int(cut[2]), int(cut[3])), 0, 0)
		return
	# Just down on a head, the stick still held from the flight doesn't walk it off the middle.
	if player.has("off") and lean < 0: speed = Vector2i.ZERO
	var by := Vector2i(roundi(speed.x / 10.0), roundi(speed.y / 10.0))
	if player.has("off"):
		by = Vector2i(roundi(speed.x / 20.0), roundi(speed.y / 20.0))
		if by == Vector2i.ZERO: by = Vector2i((Vector2(-int(player.off[0]), -int(player.off[1])).limit_length(SETTLE_CM)).round())
	if by != Vector2i.ZERO:
		var ways: Array[Vector2i] = [by, Vector2i(by.x, 0), Vector2i(0, by.y)]
		var stands := false
		for way: Vector2i in ways:
			if way == Vector2i.ZERO: continue
			_slide(sim, slot, way, int(player.height) + TOP_STEP_CM - STEP)
			stands = _stand(sim, slot, before)
			if stands: break
			player.x = before.x
			player.z = before.y
		if not is_same(sim._players[slot], player):
			_set_go(sim, slot, speed, 0) # It stepped onto a floor.
			return
		if not stands or by.x * int(player.x - before.x) + by.y * int(player.z - before.y) <= 0:
			speed = Vector2i.ZERO
			# Its friend in the way is no edge to go over.
			if aim.length_squared() * 4 >= SPEED * SPEED and not _bumped(sim, slot) and _is_edge(sim, slot, aim): lean = int(go[2]) + 1
			if lean >= LEAN_TICKS and _has_time(sim, slot, before + by):
				_float_off(sim, slot, aim, 0)
				return
			lean = mini(lean, LEAN_TICKS)
	_set_go(sim, slot, speed, lean)

## Whether what holds `slot`'s pip back toward `aim` is the edge of what it stands on, not a side.
static func _is_edge(sim: RefCounted, slot: String, aim: Vector2i) -> bool:
	var player: Dictionary = sim._players[slot]
	var here := Vector2i(int(player.x), int(player.z))
	return not _walled(_walls_near(sim, slot, 2, int(player.height) + TOP_STEP_CM - STEP), here, here + Vector2i((Vector2(aim).normalized() * 1.5).round()))

## Whether `slot`'s pip, floating off its top at `at`, comes down before the turn is over.
static func _has_time(sim: RefCounted, slot: String, at: Vector2i) -> bool:
	var height := int(sim._players[slot].height)
	var below := _under(sim, slot, at, -SKY, height, false)
	return below.is_empty() or not _runs_out(sim, slot, _fall_ticks(sim._low, height - int(below.top)))

## `slot`'s pip on a top, moved there from `before`: whether it stands on something there, the same top, one level with it, or a floor.
static func _stand(sim: RefCounted, slot: String, before: Vector2i) -> bool:
	var player: Dictionary = sim._players[slot]
	var now := Vector2i(int(player.x), int(player.z))
	var other: String = sim._other(slot)
	if str(player.surface_id) == ON + other:
		var off := now - before + Vector2i(int(player.off[0]), int(player.off[1]))
		if off.length_squared() <= HEAD_REACH_CM * HEAD_REACH_CM or off.length_squared() < Vector2i(int(player.off[0]), int(player.off[1])).length_squared():
			player.off = [off.x, off.y]
			return true
	var found := _under(sim, slot, now, int(player.height) - TOP_STEP_CM, int(player.height) + TOP_STEP_CM, false)
	if found.is_empty(): return false
	if found.kind == "top":
		player.surface_id = ON + str(found.id)
		player.height = int(found.top)
		player.erase("off")
	else: _land(sim, slot, found)
	return true

## The pip leaves what it stood on level, as from the top of a jump, and drifts down. `grace`: it walked, so a press may still jump.
static func _float_off(sim: RefCounted, slot: String, across: Vector2i, lock: int, grace: int = GRACE_TICKS) -> void:
	var player: Dictionary = sim._players[slot]
	var ride := _ride(sim, slot)
	if _on_flier(sim, slot): grace = 0
	sim._players[slot] = _counting(player, {"x": int(player.x), "z": int(player.z), "height": int(player.height), "surface_id": "", "through": 1, "air": [int(sim._low.up), int(player.height) - int(sim._low.rise), across.x, across.y, 0, 0, 0, lock, grace] + ride})
	sim._events.append("leapt:" + slot)

## A walk stopped at an edge leans out over it, `lean` ticks by now, and floats off where something stands below to land on; over
## nothing the edge holds, as in every level. How long it has leaned, 0 when no edge stops it.
static func _leans_out(sim: RefCounted, slot: String, before: Vector2i, stick: Vector2i, lean: int) -> int:
	var player: Dictionary = sim._players[slot]
	if aloft(player): return 0
	for axis in range(2):
		var aim := stick
		if absi(aim[axis]) < SPEED / 2 or (int(player.x) if axis == 0 else int(player.z)) != before[axis]: continue
		var out := Vector2i.ZERO
		out[axis] = signi(aim[axis]) * (BODY * 2 + 4)
		var at := actual(sim, slot)
		var probe := Vector2i(at.x, at.z) + out
		if _walled(_walls(sim, probe, at.y, 0), probe, probe): continue
		var found := _under(sim, slot, probe, -SKY, at.y, false)
		if found.is_empty() or int(found.top) >= at.y - STEP or _runs_out(sim, slot, _fall_ticks(sim._low, at.y - int(found.top))): continue
		if lean < (LEAN_TICKS if sim._low.decks.any(func(deck: Dictionary) -> bool: return deck.id == str(player.surface_id)) else FLOOR_LEAN): return lean
		player.x = at.x
		player.z = at.z
		player.height = at.y
		aim[axis] = signi(aim[axis]) * SPEED
		_float_off(sim, slot, aim, LOCK_TICKS)
		return 0
	return 0

## Before the pips move: where each is, for who comes down on whose head, and how far into its flight; then "aims", where each in the
## air was steered this tick (landing()).
static func places(sim: RefCounted) -> Dictionary:
	# For the whole tick: a walk's steps lay a fresh state each.
	sim._low_passes = false
	sim._low_passes = passing(sim)
	return {"p0": actual(sim, "p0"), "p1": actual(sim, "p1"), "flights": flights(sim), "aims": {}}

## After both pips moved: a pip on the other's head goes where that pip went, and one coming down on a head with empty
## hands lands on it.
static func settle(sim: RefCounted, slot: String, was: Dictionary) -> void:
	if not sim._drowned.is_empty(): return
	var player: Dictionary = sim._players[slot]
	var other: String = sim._other(slot)
	var head := actual(sim, other)
	head.y += HEAD_CM
	if str(player.surface_id) == ON + other:
		var from := Vector2i(int(player.x), int(player.z))
		var to := Vector2i(head.x + int(player.off[0]), head.z + int(player.off[1]))
		if sim.holds_item(slot) or (to != from and _walled(_walls(sim, to, head.y, 0), from, to)):
			_float_off(sim, slot, Vector2i.ZERO, 0, 0)
			return
		player.x = to.x
		player.z = to.y
		player.height = head.y
		if not _flies(sim, other): player.erase("boosts")
		return
	if not _comes_down_on(sim, slot, head, was):
		_ease(sim, slot)
		_slip(sim, slot)
		return
	# In from the rim, where it may stand.
	var from := Vector2i(int(player.x), int(player.z))
	var off := from - Vector2i(head.x, head.z)
	if off.length_squared() > HEAD_REACH_CM * HEAD_REACH_CM:
		off = Vector2i((Vector2(off).normalized() * (HEAD_REACH_CM - 1)).round())
		if _walled(_walls(sim, Vector2i(head.x, head.z) + off, head.y, 0), from, Vector2i(head.x, head.z) + off):
			_ease(sim, slot)
			return
	var air: Array = player.air
	var landed := {"x": head.x + off.x, "z": head.z + off.y, "height": head.y, "surface_id": ON + other, "off": [off.x, off.y], "go": [0, 0, -LAND_LEAN]}
	sim._players[slot] = _counting(player, landed) if _flies(sim, other) else landed
	sim._events.append("landed:" + slot)
	sim._events.append("on_head:" + slot)
	if slot == sim.active_slot: sim._cuts[_head_key(sim.tick)] = true
	if int(air[6]) > 0 and _may_leap(sim, slot): _leap(sim, slot, Vector2i(int(air[2]), int(air[3])))

## Whether `slot`'s pip comes down on its friend's `head` this tick. Full hands never stay on one (no ride past a jump): the pip comes
## down beside its friend.
static func _comes_down_on(sim: RefCounted, slot: String, head: Vector3i, was: Dictionary) -> bool:
	var player: Dictionary = sim._players[slot]
	var other: String = sim._other(slot)
	if not flying(player) or int(player.air[0]) <= int(sim._low.up) or str(sim._players[other].surface_id) == ON + slot: return false
	if Vector2i(int(player.x) - head.x, int(player.z) - head.z).length_squared() > HEAD_CATCH_CM * HEAD_CATCH_CM: return false
	if int(was[slot].y) < int(was[other].y) + OVER_CM or int(player.height) > head.y: return false
	return not sim.holds_item(slot) and _lands_on_you(sim, slot)

## What the screen shows of `slot`'s pip in low gravity (kit/low_hops.gd): "ground", the height it is over, for its shadow (cm, null over
## nothing); "thing", the head or small top it stands on or comes down on (_thing); "spot", in the air, where on a floor it comes down
## with the stick held as it is (_spot).
static func landing(sim: RefCounted, slot: String) -> Dictionary:
	var up := flying(sim._players[slot])
	var at := actual(sim, slot)
	var here := Vector2i(at.x, at.z)
	var under := _under(sim, slot, here, -SKY, at.y, true)
	var aim: Vector2i = sim._low_was.get("aims", {}).get(slot, _speed(sim._players[slot].air)) if up else Vector2i.ZERO
	var meets := _meets(sim, slot, here, _speed(sim._players[slot].air), aim) if up else {}
	var thing := _thing(sim, slot, here, aim, meets)
	# Passing over its friend's head it is over the floor beside it.
	return {"ground": _ground(sim, slot, at, under, thing.get("on", "") == ON + sim._other(slot)), "thing": thing, "spot": _spot(sim, slot, meets) if thing.is_empty() and not meets.is_empty() else {}}

## The height of what `slot`'s pip at `at` is over (cm): `under` (_under), or its friend's head where `heads` count; null over nothing.
static func _ground(sim: RefCounted, slot: String, at: Vector3i, under: Dictionary, heads: bool) -> Variant:
	var head := actual(sim, sim._other(slot))
	head.y += HEAD_CM
	if heads and head.y <= at.y and (under.is_empty() or head.y > int(under.top)) and Vector2i(head.x - at.x, head.z - at.z).length_squared() <= HEAD_CATCH_CM * HEAD_CATCH_CM: return head.y
	return null if under.is_empty() else int(under.top)

## The friend's head or the small top `slot`'s pip stands on, is steered onto ("onto"), or `meets` as it flies now: {"on": its surface_id,
## "x", "z", "top", "half": [x, z] (cm), "round", "sure": it was decided, not worked out}; {} for a floor or nothing.
static func _thing(sim: RefCounted, slot: String, here: Vector2i, aim: Vector2i, meets: Dictionary) -> Dictionary:
	var player: Dictionary = sim._players[slot]
	var up := flying(player)
	var other: String = sim._other(slot)
	var on := str(player.get("onto", "")) if up else str(player.surface_id)
	var sure := not on.is_empty()
	if not up and not on.begins_with(ON): return {}
	var head := actual(sim, other)
	if not sure:
		if not sim.holds_item(slot) and str(sim._players[other].surface_id) != ON + slot:
			var left := _ticks_to(sim._low, player.air, head.y + HEAD_CM)
			if left > 0 and left < int(meets.get("left", SKY)) and _comes_to(here, _speed(player.air), aim, left).distance_squared_to(Vector2i(head.x, head.z)) <= HEAD_CATCH_CM * HEAD_CATCH_CM: on = ON + other
		if on.is_empty() and meets.get("kind", "") == "top": on = ON + str(meets.id)
		if on.is_empty(): return {}
	if on == ON + other: return {"on": on, "x": head.x, "z": head.z, "top": head.y + HEAD_CM, "half": [HEAD_MARK_CM, HEAD_MARK_CM], "round": true, "sure": sure}
	var id := on.substr(ON.length())
	for top: Dictionary in sim._low.tops:
		if top.get("id", "") != id: continue
		var rect: Array = top.rect
		if int(rect[2]) - int(rect[0]) > THING_CM or int(rect[3]) - int(rect[1]) > THING_CM: return {}
		return {"on": on, "x": (int(rect[0]) + int(rect[2])) / 2, "z": (int(rect[1]) + int(rect[3])) / 2, "top": int(top.top), "half": [(int(rect[2]) - int(rect[0])) / 2, (int(rect[3]) - int(rect[1])) / 2], "round": top.has("round"), "sure": sure}
	return {}

## The mark of a flight that comes down on `found` (_meets): {"x", "z", "top", "room"} (cm). It keeps in from an edge and off a side,
## with "room" to the nearest, so it is never drawn over a cliff.
static func _spot(sim: RefCounted, slot: String, found: Dictionary) -> Dictionary:
	var at: Vector2i = found.at
	var off: Vector3i = found.off
	var top := int(found.top)
	var room := MARK_ROOM_CM
	for axis in range(2):
		var from := int(found.rect[axis]) + (off.x if axis == 0 else off.z)
		var to := int(found.rect[axis + 2]) + (off.x if axis == 0 else off.z)
		var inside := mini(MARK_IN_CM, (to - from) / 2)
		for side: int in [-1, 1]:
			var edge := from if side < 0 else to
			if (edge - at[axis]) * side >= MARK_ROOM_CM: continue
			var past := at
			past[axis] = edge + side * STEP
			if not _under(sim, slot, past, top - STEP, top + STEP, false).is_empty(): continue
			if (edge - at[axis]) * side < inside: at[axis] = edge - side * inside
			room = mini(room, (edge - at[axis]) * side)
	for rect: Array in _walls(sim, at, top, MARK_ROOM_CM).rects:
		var away := Vector2(at - Vector2i(clampi(at.x, int(rect[0]), int(rect[2])), clampi(at.y, int(rect[1]), int(rect[3]))))
		if away.length() > 0.0 and away.length() < MARK_IN_CM: at += Vector2i((away.normalized() * (MARK_IN_CM - away.length())).round())
		room = mini(room, maxi(MARK_IN_CM, int(away.length())))
	return {"x": at.x, "z": at.y, "top": top, "room": room}

static func _speed(air: Array) -> Vector2i:
	return Vector2i(int(air[2]), int(air[3]))

# --- The record's header ---

static func header(ticks: Array) -> String:
	return ",".join(ticks.map(func(tick: int) -> String: return str(tick)))

static func parse(text: Variant) -> Array:
	if not text is String or text.is_empty(): return []
	var ticks: Array = []
	for part: String in text.split(","):
		if not part.is_valid_int() or str(part.to_int()) != part: return []
		ticks.append(part.to_int())
	return ticks

static func header_error(value: Variant, duration: int) -> String:
	var ticks := parse(value)
	if ticks.is_empty() or header(ticks) != value: return "Invalid jumps."
	var last := -PRESS_GAP_TICKS
	for tick: int in ticks:
		if tick < last + PRESS_GAP_TICKS or tick >= duration: return "Invalid jumps."
		last = tick
	return ""

static func expand_frames(record: Dictionary, frames: Array) -> Array:
	for tick: int in parse(record.get(RECORD_KEY)):
		if tick >= 0 and tick < frames.size(): frames[tick][PRESS] = true
	return frames
