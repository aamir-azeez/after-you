extends RefCounted
## World kit: a pip's jump in low gravity (core/physical/low_gravity.gd), drawn on the spirit's own hop_lift. A press shows at
## once: the body gives, springs long on the way up, rounds out at the top and squashes as hard as it falls. While a pip is up its
## node stays on whatever is right under it (the snapshot's "ground"), so its shadow lies there; over nothing there is none.
## kit/landing_mark.gd rings where it comes down, and the thing it lands or stands on ("thing"). Visual only.
const StoneHops = preload("res://presentation/kit/stone_hops.gd")
const LandingMark = preload("res://presentation/kit/landing_mark.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
## How far (m) under the pip its hidden shadow hangs over nothing.
const VOID_DROP := 0.4
## The shadow's size up high: this much wider for each metre up, to a most.
const SPREAD := 0.28
const SPREAD_MOST := 1.5
## Walking speed (m/s) drawn while up: enough to turn, none of the steps.
const DRIFT := 0.03
## Closer to its floor than this (m), a landed pip is down.
const DOWN := 0.012
## A pip in the air is drawn from tick to tick, one behind; how it was drawn behind its walk is made up at this rate (a second).
const TICK := 1.0 / 30.0
const CATCH_UP := 12.0
## The body, as shares of its height: how it gives at the press and for how long (s), how long it gets for each m/s up and down, and
## how fast it follows.
const GIVE := 0.24
const GIVES := 0.13
const STRETCH_UP := 0.045
const STRETCH_DOWN := 0.03
const STRETCH_MOST := 0.16
const FOLLOW := 20.0
## How far back it leans going up and forward coming down (radians), for each m/s along.
const TIP := 0.045
const TIP_MOST := 0.14
## A landing's squash: a step down, and more for each m/s it falls.
const LAND := 0.07
const LAND_SPEED := 0.035
const LAND_MOST := 0.24
## The mark: its size on a floor and how much wider for each metre up, how high over it (m), how
## strong in the air and under a pip that stands, how far round a thing, and how far toward the camera on a bumpy top.
const RING := 0.34
const RING_SPREAD := 0.2
const RING_MOST := 0.6
const RING_LEAST := 0.2
const OVER := 0.045
const COMING := 1.0
const STANDING := 0.45
const ROUND_THING := 0.04
const BUMPS := 0.25
## The same for a mark on a floor, over a goal's plate or a path's stones.
const FLAT := 0.1
## With no tick for this long nobody plays, and nothing is marked.
const GONE := 0.5
## In the air the mark goes to another thing only once it was decided, or has been under the pip for this many ticks, so it never flickers.
const SURE := 3
## On a floor it goes to a spot this far off (m), or that much higher or lower, anew, never sliding over the cliff between.
const ANEW := 0.9
const LEVEL := 0.16
## A friend on its feet this near (m, flat) a pip in the air shows no name, which would lie over the jumping pip.
const NAME_NEAR := 0.95
const OTHER := {"p0": "p1", "p1": "p0"}

## Slot -> {"height" (m, null on a floor), "ground" (m or null), "thing" (what is marked, empty for the floor), "spot", "spot_from" (where
## on a floor it is marked now and a tick ago, m, null nowhere), "room" (to the nearest edge there, m) (LowGravity.landing),
## "next", "sure" (what is under it now, and for how many ticks), "tick" (of its flight), "gives" (s its take-off still gives), "from", "to" (the drawn pip's last two
## ticks, m), "since" (s since the last), "behind" (what is left of how far the drawn pip was behind, flat), "real" (m, where it is
## drawn, null once down), "speed" (m/s up), "head" (it is on its friend's head)}.
var _pips: Dictionary = {}
var _marks: Dictionary = {}

func clear() -> void:
	_pips.clear()
	for mark: RefCounted in _marks.values(): mark.release()
	_marks.clear()

func has(slot: String) -> bool: return _pips.has(slot)

## The mark of `slot`'s pip, null before it needs one.
func mark_of(slot: String) -> RefCounted: return _marks.get(slot)

## A snapshot's `player`, of a level with low gravity (it has a "ground").
func take(slot: String, player: Dictionary, immediate: bool = false) -> void:
	if not player.has("ground"): return
	var at := Vector3(float(player.x), float(player.get("height", 0)), float(player.z)) / 100.0
	var pip: Dictionary = _pips.get_or_add(slot, {"height": null, "ground": null, "thing": {}, "spot": null, "spot_from": null, "room": 0.0, "next": "", "sure": 0, "tick": 0, "gives": 0.0, "from": at, "to": at, "since": INF, "behind": Vector3.ZERO, "real": null, "speed": 0.0, "head": false})
	if immediate:
		pip.real = null
		pip.to = at
	pip.from = _between(pip)
	pip.to = at
	pip.since = 0.0
	var air: Array = player.get("air", [])
	# A press: a flight that begins, not a pip that walked off an edge.
	var tick := 0 if air.is_empty() else int(air[0])
	if tick > 0 and tick <= 2 and (int(pip.tick) == 0 or tick < int(pip.tick)): pip.gives = GIVES
	pip.tick = tick
	pip.height = null if air.is_empty() else at.y
	_take_spot(pip, player.get("spot", {}), slot)
	var thing: Dictionary = player.get("thing", {})
	var next := str(thing.get("on", ""))
	pip.sure = int(pip.sure) + 1 if next == pip.next else 1
	pip.next = next
	if next == str(pip.thing.get("on", "")): pip.thing = thing
	elif pip.height == null or tick <= SURE or int(pip.sure) >= SURE or bool(thing.get("sure", false)):
		pip.thing = thing
		if _marks.has(slot): _marks[slot].leave()
	pip.head = str(player.get("surface_id", "")) in [LowGravity.ON + "p0", LowGravity.ON + "p1"]
	pip.ground = null if player.ground == null else float(player.ground) / 100.0

## Where on a floor it comes down; down on it already, it stays marked until the drawn pip is there too.
func _take_spot(pip: Dictionary, spot: Dictionary, slot: String) -> void:
	if spot.is_empty():
		if pip.height == null: pip.spot_from = pip.spot
		else: pip.spot = null
		return
	var at := Vector3(spot.x, spot.top, spot.z) / 100.0
	var anew: bool = pip.spot == null or absf(pip.spot.y - at.y) > LEVEL or (pip.spot as Vector3).distance_to(at) > ANEW
	if anew and _marks.has(slot): _marks[slot].leave()
	pip.spot_from = at if anew else pip.spot
	pip.spot = at
	pip.room = float(spot.room) / 100.0

static func _between(pip: Dictionary) -> Vector3:
	return (pip.from as Vector3).lerp(pip.to, clampf(float(pip.since) / TICK, 0.0, 1.0))

## Moves `actor` toward `target` and draws its jump; false when it is on its feet and the world moves it as ever.
func apply(actor: Object, slot: String, target: Vector3, weight: float, delta: float) -> bool:
	if not _pips.has(slot): return false
	var pip: Dictionary = _pips[slot]
	pip.since = float(pip.since) + delta
	var up: bool = pip.height != null
	if not up and pip.real == null:
		_shade(actor, 0.0, true, (pip.thing as Dictionary).is_empty() or float(pip.since) >= GONE)
		return false
	if pip.real == null:
		pip.real = actor.position.y + actor.footing
		pip.from = Vector3(pip.from.x, pip.real, pip.from.z)
		pip.behind = Vector3(actor.position.x - pip.from.x, 0, actor.position.z - pip.from.z)
		pip.speed = 0.0
		actor.hop_give = GIVE if float(pip.gives) > 0.0 else 0.0
		actor.hop_tip = 0.0
	# What it is on may carry it while it comes down on it.
	var at: Vector3 = _between(pip) + (Vector3.ZERO if up else target - pip.to)
	pip.behind = (pip.behind as Vector3) * exp(-CATCH_UP * delta)
	at += pip.behind
	if delta > 0.0: pip.speed = lerpf(float(pip.speed), (at.y - float(pip.real)) / delta, 1.0 - exp(-FOLLOW * delta))
	var along := Vector2(at.x - actor.position.x, at.z - actor.position.z).length() / maxf(delta, 0.001)
	pip.real = at.y
	var over: bool = not up or pip.ground != null
	var floor_y: float = at.y if not over else target.y if not up else minf(float(pip.ground), at.y)
	if not over: floor_y -= VOID_DROP
	if not up: floor_y = minf(floor_y, at.y)
	actor.position = Vector3(at.x, floor_y, at.z)
	actor.footing = 0.0
	actor.hop_busy = true
	actor.hop_true = true
	actor.hop_squat = false
	actor.hop_crouch = 0.0
	actor.hop_kind = "stone"
	actor.hop_lift = maxf(0.0, at.y - floor_y)
	var speed: float = pip.speed
	var follow := 1.0 - exp(-FOLLOW * delta)
	pip.gives = float(pip.gives) - delta
	actor.hop_give = lerpf(actor.hop_give, GIVE if float(pip.gives) > 0.0 else -minf(speed * STRETCH_UP if speed > 0.0 else -speed * STRETCH_DOWN, STRETCH_MOST), follow)
	actor.hop_tip = lerpf(actor.hop_tip, clampf(-signf(speed) * minf(absf(speed), 1.0) * along * TIP, -TIP_MOST, TIP_MOST), follow)
	_shade(actor, actor.hop_lift, over, false)
	if not up and at.y - floor_y <= DOWN and float(pip.since) >= TICK:
		pip.real = null
		actor.hop_lift = 0.0
		actor.hop_busy = false
		actor.hop_true = false
		actor.hop_give = 0.0
		actor.hop_tip = 0.0
		# On the friend's head the sound map's boing is the landing (chapter_sound_map.gd).
		if not pip.head: actor.hop_landed.emit("space")
		actor.play_squash(minf(LAND - speed * LAND_SPEED, LAND_MOST))
		if _marks.has(slot) and not (pip.thing as Dictionary).is_empty(): _marks[slot].land()
	return true

## How far (m) `slot`'s pip goes down with the friend it stands on, as that one's body gives.
func dip(slot: String, actors: Dictionary) -> float:
	if not _pips.has(slot) or not _pips[slot].head: return 0.0
	var friend: Variant = actors.get(OTHER[slot])
	return 0.0 if friend == null else friend.landing_squash() * LowGravity.HEAD_CM / 100.0

## Once a frame, after the pips are moved: each one's mark. A pip whose head is marked puts its name away (kit/badge_label.gd).
func mark(actors: Dictionary, delta: float, reduced: bool) -> void:
	for slot: String in _pips:
		var pip: Dictionary = _pips[slot]
		var actor: Node3D = actors.get(slot)
		if actor == null: continue
		var up: bool = pip.real != null
		var thing: Dictionary = pip.thing
		var friend: Variant = actors.get(OTHER[slot])
		var on_friend: bool = friend != null and str(thing.get("on", "")) == LowGravity.ON + OTHER[slot]
		if friend != null: friend.topped = actor.visible and (on_friend or up and _pips.get(OTHER[slot], {}).get("real") == null and Vector2(friend.position.x - actor.position.x, friend.position.z - actor.position.z).length() < NAME_NEAR)
		var wanted: bool = actor.visible and float(pip.since) < GONE and (not thing.is_empty() or up and pip.spot != null)
		if not wanted:
			if _marks.has(slot): _marks[slot].fade(delta, reduced)
			continue
		if not _marks.has(slot): _marks[slot] = LandingMark.on(actor.get_parent(), actor.ground_ring.material_override.albedo_color)
		var strength := COMING if up else STANDING
		if thing.is_empty():
			var spot := (pip.spot_from as Vector3).lerp(pip.spot, clampf(float(pip.since) / TICK, 0.0, 1.0))
			var ring := minf(minf(RING + maxf(0.0, float(pip.real) - spot.y) * RING_SPREAD, RING_MOST), maxf(float(pip.room), RING_LEAST))
			_marks[slot].show(spot + Vector3(0, OVER, 0), Vector2(ring, ring), true, strength, FLAT, delta, reduced, true)
			continue
		var at := Vector3(thing.x, thing.top, thing.z) / 100.0
		# A friend is drawn a little behind its tick, and gives as it is landed on.
		if on_friend: at = friend.position + Vector3(0, friend.hop_lift + (1.0 - friend.landing_squash()) * LowGravity.HEAD_CM / 100.0, 0)
		_marks[slot].show(at + Vector3(0, OVER, 0), Vector2(thing.half[0], thing.half[1]) / 100.0 + Vector2.ONE * ROUND_THING, thing.round, strength, BUMPS, delta, reduced)

## What the spirit's own motion is told it moved: enough to face the way it drifts, no steps and no fall.
static func drift(moved: Vector3, delta: float) -> Vector3:
	var flat := Vector3(moved.x, 0, moved.z)
	return flat.normalized() * DRIFT * delta if flat.length() > DRIFT * delta else Vector3.ZERO

## The pip's own shadow and ring; the ring gives way to the mark.
func _shade(actor: Object, lift: float, over: bool, ring: bool) -> void:
	var spread := minf(1.0 + lift * SPREAD, SPREAD_MOST)
	actor.ground_shadow.visible = over
	actor.ground_ring.visible = ring
	actor.ground_shadow.scale = Vector3(spread, 1.0, spread)
