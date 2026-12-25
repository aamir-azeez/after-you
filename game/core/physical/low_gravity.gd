extends RefCounted
## Low gravity (space levels): one data value, and a jump.
##
## A level opts in with "gravity": "low" (KINDS), or its own {"percent": p, "jump": true}. Without the field nothing here runs and
## every state, hash and recording is as it was. `percent` is the level's gravity as a share of the ground's:
## the stepping stone hop (hop_path.gd: its squat, its flight's ticks, the 20 cm its arc rises) rises higher
## and lasts longer by 100 / percent, and a thrown thing flies slower (slowed()).
##
## Everything solid can be stood on. A top is an island, an open crossing, a platform's deck where it is this
## tick, a level obstacle with a "top_cm" (one without is a wall to the sky), a solid prop or control
## (Solid.top_cm, the one place a prop's height comes from), or the other pip's head. Sides are walls until the
## feet clear the top (a "canopy" has none: pips rise through it, and so has a platform's deck unless its platform is
## "solid": a pop-up whose paper walls stand under it, straight up from its lowest stop). So only height, distance and what moves keep a pip out: a low gate or rail stops no one.
##
## Pips bonk here as on the ground (pip_contact.gd): in the air or on a prop the live pip stops at its friend's body,
## slides down beside it and never through; only a head is stood on. The friend's replay goes on, the live pip slips aside.
##
## All whole numbers and ticks, decided in the simulation (core/journey/simulation.gd calls move() and
## settle()), so live play, a memory, a retry and a replay agree. A press is one recorded tick (RECORD_KEY).
##
## A pip's state gains, only while it needs them:
##   "air": [tick, base, vx, vz, rest x, rest z, buffered press, lock]: tick below 0 is the squat (it still
##          stands on its floor); then height = base + rise(tick), v in tenths of a cm a tick, rest the
##          tenths left over; lock counts the ticks a step off an edge ignores the edge it left. surface_id is "" in flight.
##          Off a car (a platform's deck: a wagon, a raft) three more, [..., platform, x, z]: where its corner was last
##          tick. The pip goes as far as the car goes each tick, moving, stopped or turned back, so it stays over it.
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
## The stone hop's own numbers (stone_hops.gd FEEL height, and a 40 cm gap's flight).
const HOP_CM := 20
const HOP_TICKS := HopPath.AIR_BASE_TICKS + 40 * HopPath.AIR_TICKS_PER_M / 100
## Across, in tenths of a cm a tick, and how much of it the stick turns each tick (half that lets go).
const SPEED := 60
const STEER := 4
## A press this many ticks before landing jumps again at once.
const BUFFER_TICKS := 6
const LOCK_TICKS := 8
## How far a deck lifts a pip while it squats, at most.
const SQUAT_LIFT_CM := HopPath.SQUAT_TICKS * maxi(PiecesRules.LIFT_CM_A_SECOND, PiecesRules.RAFT_CM_A_SECOND) / PiecesRules.TICKS_A_SECOND + 1
const BODY := Solid.BODY_CM
const STEP := Navigation.STEP_CM
## A pip's head: how high over its feet, and how far from its middle another pip still stands on it.
const HEAD_CM := 84
const HEAD_REACH_CM := 22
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
const KEPT: Array[String] = ["air", "boosts"]
## Not in the air (flights()).
const STANDS := -1000
## How far past a prop's edge a pip's middle still stands on it, and past a floor's edge it is still caught.
const TOP_GRIP_CM := 8
## On a prop's top a pip walks up or down this much (a roof's slope); more is a jump or a float down.
const TOP_STEP_CM := 20
const EDGE_GRIP_CM := 8
## How far below the lowest floor a pip drifts before its turn ends.
const FALL_CM := 170
const SKY := 1 << 20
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
		drums.append({"id": str(solid.id), "x": int(solid.position_cm[0]), "z": int(solid.position_cm[1]), "radius": int(solid.solid.radius_cm), "canopy": bool(solid.solid.get("canopy", false)), "top": int(heights.get(str(solid.get("surface_id", "")), 0)) + Solid.top_cm(solid)})
	landings.append_array(boxes.filter(func(box: Dictionary) -> bool: return box.stands))
	for drum: Dictionary in drums: landings.append({"rect": [drum.x - drum.radius, drum.z - drum.radius, drum.x + drum.radius, drum.z + drum.radius], "top": drum.top})
	return {"rise": HOP_CM * 100 / percent, "ticks": HOP_TICKS * 100 / percent / 2 * 2, "floors": floors, "bridges": bridges, "decks": decks, "boxes": boxes, "drums": drums, "landings": landings, "lowest": lowest}

## How far over its take-off a pip is `tick` ticks into a flight (below it, past the end).
static func rise(low: Dictionary, tick: int) -> int:
	var ticks := int(low.ticks)
	return 4 * int(low.rise) * tick * (ticks - tick) / (ticks * ticks)

## The furthest across a jump lands, in cm, on something `up` cm over its take-off (below it: negative); -1 when that
## is over the jump's height. No flight goes further (tests/test_low_gravity.gd measures it); the edges' grip is in it.
static func reach_cm(low: Dictionary, up: int, carried: int = 0) -> int:
	if up > int(low.rise): return -1
	var ticks := int(low.ticks) / 2
	while ticks < int(low.ticks) * 4 and rise(low, ticks + 1) >= up: ticks += 1
	return (ticks + 1) * (SPEED + carried * 10) / 10 + TOP_GRIP_CM * 2

## One tick of `slot`'s pip.
static func move(sim: RefCounted, frame: Dictionary, slot: String) -> void:
	var player: Dictionary = sim._players[slot]
	var pressed := frame.has(PRESS)
	if player.has("boosts"): player.boosts[1] = maxi(0, int(player.boosts[1]) - 1)
	if pressed and (player.has("air") or _on_flier(sim, slot)):
		var boosts: Array = player.get("boosts", [0, 0, true])
		player["boosts"] = [boosts[0], CLEAN_TICKS, int(boosts[1]) == 0]
	if player.has("air"):
		if pressed: player.air[6] = BUFFER_TICKS
		_fly(sim, frame, slot)
	elif pressed and _may_leap(sim, slot): _squat(sim, slot)
	elif str(player.surface_id).begins_with(ON): _walk_top(sim, frame, slot)
	else:
		if pressed: sim._events.append(("jump_late:" if may_jump(sim, slot) else "jump_full:") + slot)
		var before := Vector2i(int(player.x), int(player.z))
		sim._walk_frame(frame, slot)
		_step_off(sim, frame, slot, before)

## Both hands are for the jump, as on a ladder or a stone: a pip carrying something puts it down or throws it first.
static func may_jump(sim: RefCounted, slot: String) -> bool:
	return sim._drowned.is_empty() and not sim.holds_item(slot)

## Whether the turn may be over before a jump from here comes down: no turn ends in the air.
static func jump_late(sim: RefCounted, slot: String) -> bool:
	return _runs_out(sim, slot, HopPath.SQUAT_TICKS + int(sim._low.ticks)) or slot == sim.active_slot and _runs_out(sim, slot, longest_ticks(sim, slot))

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
	return bool(boosts[2]) and int(boosts[0]) < BOOSTS_IN_A_ROW and absi(_flight(sim, sim._other(slot)) - int(sim._low.ticks) / 2) <= TOP_TICKS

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
		var below: Variant = ground(sim, slot)
		if below != null: at.y = below
	for deck: Dictionary in low.decks:
		if deck.id == str(sim._players[slot].surface_id): at.y += clampi(int(deck.sweep.high) - at.y, 0, SQUAT_LIFT_CM)
	var here := Vector2i(at.x, at.z)
	var island: Dictionary = {}
	for floor: Dictionary in low.floors:
		if int(floor.top) <= at.y and _apart(here, floor.rect) == 0 and (island.is_empty() or int(floor.top) > int(island.top)): island = floor
	# A flying friend takes it along while it squats, and up to the top at most.
	var along := 0
	if _on_flier(sim, slot):
		along = HopPath.SQUAT_TICKS * SPEED / 10
		at.y += int(low.rise) - rise(low, int(low.ticks) / 2 - TOP_TICKS)
	var lowest := at.y
	var carried := _carried_cm(sim, slot)
	for landing: Dictionary in low.landings:
		if int(landing.top) < lowest and _reaches(low, here, at.y, landing, island, carried, along): lowest = int(landing.top)
	return HopPath.SQUAT_TICKS + int(low.ticks) / 2 + _fall_ticks(low, int(low.rise) + at.y - lowest)

## Whether a jump from `here`, `height` cm up, may come down on `landing`. One lower than the `island` under it is met only
## past the island's edge, and only where the jump is over that edge before it is back down on the island.
static func _reaches(low: Dictionary, here: Vector2i, height: int, landing: Dictionary, island: Dictionary, carried: int, along: int = 0) -> bool:
	var reach := reach_cm(low, int(landing.top) - height, carried) + along
	var rect: Array = landing.rect
	if island.is_empty() or int(landing.top) >= int(island.top): return _apart(here, rect) <= reach * reach
	var own: Array = island.rect
	var edge := mini(mini(here.x - int(own[0]), int(own[2]) - here.x), mini(here.y - int(own[1]), int(own[3]) - here.y))
	if edge > reach_cm(low, int(island.top) - height, carried) + along: return false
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

## The ticks a pip that floats off something takes to come `drop` cm down.
static func _fall_ticks(low: Dictionary, drop: int) -> int:
	var half := int(low.ticks) / 2
	var ticks := 1
	while int(low.rise) - rise(low, half + ticks) < drop: ticks += 1
	return ticks

## In the air (a squat still stands on its floor).
static func flying(player: Dictionary) -> bool:
	return player.has("air") and int(player.air[0]) >= 0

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

static func _squat(sim: RefCounted, slot: String) -> void:
	var player: Dictionary = sim._players[slot]
	player["air"] = [-HopPath.SQUAT_TICKS, 0, 0, 0, 0, 0, 0, 0]
	sim._events.append("jump:" + slot)
	if _on_flier(sim, slot):
		player.boosts[0] = int(player.boosts[0]) + 1
		sim._events.append("boosted:" + slot)
	else: player.erase("boosts")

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
	var ride: Array = air.slice(8) if air.size() > 8 else _ride(sim, slot)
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

static func _fly(sim: RefCounted, frame: Dictionary, slot: String) -> void:
	var low: Dictionary = sim._low
	var player: Dictionary = sim._players[slot]
	var air: Array = player.air
	air[0] = int(air[0]) + 1
	air[6] = maxi(0, int(air[6]) - 1)
	var tick := int(air[0])
	if tick < 0: return
	var aim := _aim(frame)
	if tick == 0:
		var at := actual(sim, slot)
		sim._players[slot] = _counting(player, {"x": at.x, "z": at.z, "height": at.y, "surface_id": "", "air": [0, at.y, aim.x, aim.y, 0, 0, int(air[6]), 0] + _ride(sim, slot)})
		sim._events.append("leapt:" + slot)
		return
	var lock := int(air[7])
	if lock > 0: air[7] = lock - 1
	else:
		var turn := STEER if aim != Vector2i.ZERO else STEER / 2
		air[2] = int(air[2]) + clampi(aim.x - int(air[2]), -turn, turn)
		air[3] = int(air[3]) + clampi(aim.y - int(air[3]), -turn, turn)
	# What its feet are over: never more than the flight rises to, so every side they pass is a top they land on (below).
	# A step off an edge is over that edge until the lock runs out.
	var most := int(air[1]) + int(low.rise)
	var clear := mini(int(player.height) if lock == 0 else most, most - STEP)
	# How far the car it jumped from went this tick, whether it rolls on, stops or turns back.
	var along := Vector2i.ZERO
	if air.size() > 8:
		var now := _corner_now(sim, int(air[8]))
		along = now - Vector2i(int(air[9]), int(air[10]))
		air[9] = now.x
		air[10] = now.y
	var across := Vector2i(int(air[2]) + int(air[4]), int(air[3]) + int(air[5])) + along * 10
	var whole := Vector2i(across.x / 10, across.y / 10)
	air[4] = across.x - whole.x * 10
	air[5] = across.y - whole.y * 10
	var cut := _cut(sim, slot)
	if not cut.is_empty():
		whole = Vector2i(cut[0], cut[1])
		_set_speed(air, Vector2i(cut[2], cut[3]))
	var was := Vector2i(int(player.x), int(player.z))
	if not _slide(sim, slot, whole, clear):
		# Against a wall it only keeps the speed along it.
		if not _open(sim, slot, Vector2i(signi(whole.x), 0), clear): air[2] = 0
		if not _open(sim, slot, Vector2i(0, signi(whole.y)), clear): air[3] = 0
		if _bumped(sim, slot): _set_speed(air, Vector2i.ZERO)
	_keep_cut(sim, slot, was)
	var from := int(player.height)
	var to := int(air[1]) + rise(low, tick)
	player.height = to
	if tick * 2 <= int(low.ticks): return
	# While it is locked it comes down only on what it nears, never on the floor it leaves; as the lock runs out, on
	# whatever it was stopped over.
	var found := _under(sim, slot, Vector2i(int(player.x), int(player.z)), to, most if lock > 0 else mini(from + STEP, most), true, was if lock > 1 else null, along)
	if not found.is_empty(): _land(sim, slot, found)
	elif to < int(low.lowest) - FALL_CM: sim._lose_footing(slot, "")

static func _set_speed(air: Array, speed: Vector2i) -> void:
	air[2] = speed.x
	air[3] = speed.y
	air[4] = 0
	air[5] = 0

# --- Pips bonk ---

## Whether the pips' bodies are at one height, neither standing on the other's head.
static func abreast(sim: RefCounted) -> bool:
	for slot: String in ["p0", "p1"]:
		if str(sim._players[slot].surface_id) == ON + sim._other(slot): return false
	return absi(actual(sim, "p0").y - actual(sim, "p1").y) < OVER_CM

## Whether `slot`'s own way was stopped at the other's body this tick: only ever the live pip's, the friend's replay goes on.
static func _bumped(sim: RefCounted, slot: String) -> bool:
	return sim._low_bumped and slot == sim.active_slot

## The live pip's turn keeps what a bonk made of its tick ([x, z] it went, then its speed), so that turn's replay goes just as far.
static func _keep_cut(sim: RefCounted, slot: String, was: Vector2i) -> void:
	if not _bumped(sim, slot): return
	var player: Dictionary = sim._players[slot]
	var air: Array = player.get("air", [0, 0, 0, 0])
	sim._cuts[sim.tick] = [int(player.x) - was.x, int(player.z) - was.y, int(air[2]), int(air[3])]

static func _cut(sim: RefCounted, slot: String) -> Array:
	if slot == sim.active_slot or sim._friend_cuts.is_empty(): return []
	var cut: Variant = sim._friend_cuts.get(sim.handoff_tick + sim.tick)
	return cut if cut is Array else []

static func _head_key(tick: int) -> String:
	return "head:%d" % tick

## Whether `slot`'s pip may come down on the other's head: the friend's replay only where its own turn did (about then), so a
## live pip in its way sends the rest of it nowhere else.
static func _lands_on_you(sim: RefCounted, slot: String) -> bool:
	if not sim._bonks or slot == sim.active_slot: return true
	var now: int = sim.handoff_tick + sim.tick
	return range(now - HEAD_TICKS, now + HEAD_TICKS + 1).any(func(tick: int) -> bool: return sim._friend_cuts.has(_head_key(tick)))

## The live pip inside its friend's body, in the air or on a prop, slips out of it (its friend came there, or it came down
## beside its friend), off the prop too. On the ground it steps out from under a friend coming down.
static func _slip(sim: RefCounted, slot: String) -> void:
	var player: Dictionary = sim._players[slot]
	if not sim._bonks or slot != sim.active_slot or not abreast(sim) or "landed:" + slot in sim._events: return
	if not aloft(player) and not flying(sim._players[sim._other(slot)]): return
	var other := actual(sim, sim._other(slot))
	var was := Vector2i(int(player.x), int(player.z))
	var way := was - Vector2i(other.x, other.z)
	if way.length_squared() >= PipContact.BODY_CM * PipContact.BODY_CM: return
	if way == Vector2i.ZERO: way = Vector2i(1 if slot == "p1" else -1, 0)
	var out := Vector2(way).normalized()
	var step := out * minf(PipContact.ASIDE_CM, ceilf(PipContact.BODY_CM - Vector2(way).length()) + 1.0)
	sim._bonk("aside", slot)
	if not aloft(player):
		for turn: Vector2 in [out, out.orthogonal(), -out.orthogonal()]:
			var to := was + Vector2i((turn * PipContact.ASIDE_CM).round())
			if sim._aside_at(slot, to).is_empty(): continue
			sim._step_to(to)
			return
		return
	sim._low_bumped = true
	var on_top: bool = not player.has("air")
	_slide(sim, slot, Vector2i(roundi(step.x), roundi(step.y)), int(player.height) + (TOP_STEP_CM - STEP if on_top else -STEP))
	if on_top: _stand(sim, slot, was, Vector2i(roundi(out.x * SPEED), roundi(out.y * SPEED)))
	elif int(player.air[2]) * way.x + int(player.air[3]) * way.y < 0: _set_speed(player.air, Vector2i.ZERO)
	_keep_cut(sim, slot, Vector2i(sim._low_was[slot].x, sim._low_was[slot].z))

## Moves `slot` by `by` whole cm, one at a time, sliding along what its feet (at `feet`) have not cleared:
## whether it got all the way. The live pip stops where it meets its friend's body.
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
		if unit.x != 0 and unit.y != 0 and not _shift(sim, slot, Vector2i(unit.x, 0), walls): _shift(sim, slot, Vector2i(0, unit.y), walls)
	return whole

## Where the other pip's body is, when `slot`'s could meet it within `steps` cm; else null.
static func _body_near(sim: RefCounted, slot: String, steps: int) -> Variant:
	if not sim._bonks or not abreast(sim): return null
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
		if int(drum.top) <= feet + STEP or drum.canopy: continue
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
		var reach := int(drum.radius) + TOP_GRIP_CM
		if _between(drum, low_cm, high_cm, best) and point.distance_squared_to(Vector2i(int(drum.x), int(drum.z))) <= reach * reach: best = {"kind": "top", "id": drum.id, "top": int(drum.top)}
	return best

static func _nears(was: Variant, now: Vector2i, rect: Array) -> bool:
	return was == null or _apart(now, rect) < _apart(was, rect)

static func _between(top: Dictionary, low_cm: int, high_cm: int, best: Dictionary) -> bool:
	return int(top.top) >= low_cm and int(top.top) <= high_cm and (best.is_empty() or int(top.top) > int(best.top))

## Sets `slot`'s pip down on `found` (_under): its whole footprint on a floor, as a pip walks one.
static func _land(sim: RefCounted, slot: String, found: Dictionary) -> void:
	var player: Dictionary = sim._players[slot]
	var again: bool = player.has("air") and int(player.air[6]) > 0
	var at := Vector2i(int(player.x), int(player.z))
	var landed := {"x": at.x, "z": at.y, "height": int(found.top), "surface_id": ON + str(found.id)}
	if found.kind != "top":
		var off: Vector3i = found.get("off", Vector3i.ZERO)
		var rect: Array = found.rect
		landed = {"x": clampi(at.x - off.x, int(rect[0]) + BODY, int(rect[2]) - BODY), "z": clampi(at.y - off.z, int(rect[1]) + BODY, int(rect[3]) - BODY), "height": int(found.top) - off.y, "surface_id": str(found.id)}
		var spot: Dictionary = sim._footing_near(landed, slot, sim._navigation_cells())
		if not spot.is_empty(): landed = spot
	sim._players[slot] = landed
	sim._events.append("landed:" + slot)
	if again and _may_leap(sim, slot): _squat(sim, slot)

## Walking on a prop's top or a friend's head: past its edge the pip steps onto what is level with it, or floats off.
static func _walk_top(sim: RefCounted, frame: Dictionary, slot: String) -> void:
	var aim := _aim(frame)
	var by := Vector2i(aim.x * sim.MOVE_PER_TICK / SPEED, aim.y * sim.MOVE_PER_TICK / SPEED)
	var cut := _cut(sim, slot)
	if not cut.is_empty():
		by = Vector2i(cut[0], cut[1])
		aim = Vector2i(cut[2], cut[3])
	if by == Vector2i.ZERO: return
	var player: Dictionary = sim._players[slot]
	var before := Vector2i(int(player.x), int(player.z))
	_slide(sim, slot, by, int(player.height) + TOP_STEP_CM - STEP)
	_keep_cut(sim, slot, before)
	_stand(sim, slot, before, aim)

## `slot`'s pip on a top, moved there from `before`: what it stands on now, or it floats off the way `aim` goes.
static func _stand(sim: RefCounted, slot: String, before: Vector2i, aim: Vector2i) -> void:
	var player: Dictionary = sim._players[slot]
	var now := Vector2i(int(player.x), int(player.z))
	if now == before: return
	var other: String = sim._other(slot)
	if str(player.surface_id) == ON + other:
		var off := now - before + Vector2i(int(player.off[0]), int(player.off[1]))
		player.off = [off.x, off.y]
		if off.length_squared() <= HEAD_REACH_CM * HEAD_REACH_CM: return
	var found := _under(sim, slot, now, int(player.height) - TOP_STEP_CM, int(player.height) + TOP_STEP_CM, false)
	if not found.is_empty() and found.kind == "top":
		player.surface_id = ON + str(found.id)
		player.height = int(found.top)
		player.erase("off")
	elif not found.is_empty(): _land(sim, slot, found)
	else:
		var below := _under(sim, slot, now, -SKY, int(player.height), false)
		if not below.is_empty() and _runs_out(sim, slot, _fall_ticks(sim._low, int(player.height) - int(below.top))):
			player.x = before.x
			player.z = before.y
			if player.has("off"): player.off = [int(player.off[0]) - now.x + before.x, int(player.off[1]) - now.y + before.y]
		else: _float_off(sim, slot, aim, 0)

## The pip leaves what it stood on level, as from the top of a hop, and drifts down.
static func _float_off(sim: RefCounted, slot: String, across: Vector2i, lock: int) -> void:
	var player: Dictionary = sim._players[slot]
	var half := int(sim._low.ticks) / 2
	sim._players[slot] = _counting(player, {"x": int(player.x), "z": int(player.z), "height": int(player.height), "surface_id": "", "air": [half, int(player.height) - int(sim._low.rise), across.x, across.y, 0, 0, 0, lock] + _ride(sim, slot)})
	sim._events.append("leapt:" + slot)

## A walk stopped at an edge floats off it where something stands below to land on; over nothing the edge holds, as in every level.
static func _step_off(sim: RefCounted, frame: Dictionary, slot: String, before: Vector2i) -> void:
	var player: Dictionary = sim._players[slot]
	if not sim._drowned.is_empty() or aloft(player): return
	# Stopped by its friend, not by the edge.
	if (sim._met if slot == sim.active_slot else sim._friend_cuts.get(sim.handoff_tick + sim.tick) is int): return
	var aim := _aim(frame)
	for axis in range(2):
		if absi(aim[axis]) < SPEED / 2 or (int(player.x) if axis == 0 else int(player.z)) != before[axis]: continue
		var out := Vector2i.ZERO
		out[axis] = signi(aim[axis]) * (BODY * 2 + 4)
		var at := actual(sim, slot)
		var probe := Vector2i(at.x, at.z) + out
		if _walled(_walls(sim, probe, at.y, 0), probe, probe): continue
		var found := _under(sim, slot, probe, -SKY, at.y, false)
		if found.is_empty() or int(found.top) >= at.y - STEP or _runs_out(sim, slot, _fall_ticks(sim._low, at.y - int(found.top))): continue
		player.x = at.x
		player.z = at.z
		player.height = at.y
		aim[axis] = signi(aim[axis]) * SPEED
		_float_off(sim, slot, aim, LOCK_TICKS)
		return

## Before the pips move: where each is, for who comes down on whose head, and how far into its flight.
static func places(sim: RefCounted) -> Dictionary:
	return {"p0": actual(sim, "p0"), "p1": actual(sim, "p1"), "flights": flights(sim)}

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
			_float_off(sim, slot, Vector2i.ZERO, 0)
			return
		player.x = to.x
		player.z = to.y
		player.height = head.y
		if not _flies(sim, other): player.erase("boosts")
		return
	var off := Vector2i(int(player.x) - head.x, int(player.z) - head.z)
	var falls: bool = player.has("air") and int(player.air[0]) * 2 > int(sim._low.ticks) and str(sim._players[other].surface_id) != ON + slot
	# Full hands never stay on a head (no ride past a jump): the pip slips down beside its friend.
	if falls and (sim.holds_item(slot) or not _lands_on_you(sim, slot)): falls = false
	if not falls or off.length_squared() > HEAD_REACH_CM * HEAD_REACH_CM or int(was[slot].y) < int(was[other].y) + OVER_CM or int(player.height) > head.y:
		_slip(sim, slot)
		return
	var again := int(player.air[6]) > 0
	var landed := {"x": int(player.x), "z": int(player.z), "height": head.y, "surface_id": ON + other, "off": [off.x, off.y]}
	sim._players[slot] = _counting(player, landed) if _flies(sim, other) else landed
	sim._events.append("landed:" + slot)
	sim._events.append("on_head:" + slot)
	if slot == sim.active_slot: sim._cuts[_head_key(sim.tick)] = true
	if again and _may_leap(sim, slot): _squat(sim, slot)

## The top a pip would come down on now, for its landing shadow: its height (cm), or null over nothing.
static func ground(sim: RefCounted, slot: String) -> Variant:
	var at := actual(sim, slot)
	var found := _under(sim, slot, Vector2i(at.x, at.z), -SKY, at.y, true)
	var head := actual(sim, sim._other(slot))
	head.y += HEAD_CM
	if head.y <= at.y and (found.is_empty() or head.y > int(found.top)) and Vector2i(head.x - at.x, head.z - at.z).length_squared() <= HEAD_REACH_CM * HEAD_REACH_CM: return head.y
	return null if found.is_empty() else int(found.top)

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
