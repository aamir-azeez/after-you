extends RefCounted
## World kit: the hop a pip's body does from one stepping stone (or log) to the
## next. Presentation only: the simulation, the pip's position, its recording
## and every fingerprint stay as they are. The one shared path for every world
## and every level (zero per-level code).
##
## In play and in every replay the hop is the simulation's own: each snapshot
## hands the pip's "hop" (core/physical/hop_path.gd: its squat and flight in
## ticks, from and to where along its row) to `fly()`, and each frame `apply()`
## lifts the body by how far the drawn pip has come from the take-off to the
## landing, eased between the simulation's ticks like the pip's walk. So the
## drawn leap lasts exactly the flight's ticks (one tick behind, as the drawn pip
## is), wherever across the lane it is, and live play, a replay and fast-forward
## draw the same hop.
##
## An ending (no simulation) draws its walks over its own landings (`rows`,
## services/ending_scene.gd hop_rows): the lift is a function of where the pip
## is drawn. SpiritVisual.hop_lift lays it on the body; Reduce motion draws less.
const HopPath = preload("res://core/physical/hop_path.gd")
## The hop's look, all in one place with its timing (HopPath SQUAT_TICKS, AIR_BASE_TICKS,
## AIR_TICKS_PER_M): `height` (m) the top of the arc by piece type; `hang` 0 for a plain
## ballistic arc, up to 1 for a pip that lingers at the top; `crouch` (a share of the body)
## how deep it squats on the rim before it springs; `squash` how hard it lands.
const FEEL := {"height": {"stone": 0.20, "log": 0.16}, "hang": 0.0, "crouch": 0.10, "squash": 0.06}
## An ending's walk crouches over this last stretch (m) of a landing before each gap
## and takes the same stretch on landing.
const CROUCH_ZONE := 0.10
## Piece type -> how far to either side of the line between two landings (m) an
## ending's walk still hops. A new hopping piece (a floating log, a lily pad) adds
## one row here and a height in FEEL.
const TYPES := {"stone": {"reach": 0.4}, "log": {"reach": 0.4}}
## How quickly (a share a frame) the drawn crouch follows the simulation's squat.
const CROUCH_FOLLOW := 0.35
## How far (m) the pip may walk on from a landing while its drawn self still comes down: further means it
## went somewhere else (a retry, a jump to a new state), and the hop is dropped.
const LANDED_REACH := 1.0
## One simulation tick (s), until the snapshots show how far apart they come.
const TICK := 1.0 / 30.0

## [{"kind", "spots": [{"at": Vector2, "radius": float}]}], one per crossing,
## its spots in order along it, in the world's metres on the ground plane.
var rows: Array = []

## Each pip's hop from the simulation, by slot: {"from", "to" (Vector2 m on the ground
## plane), "kind", "squat" (0 to 1, the crouch the tick asks for), "done" (how far
## through the flight the latest snapshot is, 0 to 1), "was" (how far the drawn hop was
## when it came), "since" and "every" (s since that snapshot, and between the last two),
## "shown" (how far the drawn hop is), "ended" (the simulation has landed it; the drawn
## hop may still be coming down), "next" (the hop after it, once the simulation has
## begun it, or {})}.
var flights: Dictionary = {}

func clear() -> void:
	rows.clear()
	flights.clear()

## Takes `player`'s hop from a snapshot (its state; "hop" [dx, dz, tick, from, to(, 1 back)]
## while it hops) for the pip of `slot`, on a crossing of piece type `kind`. `immediate`
## (a jump to a new state) drops any hop in progress.
func fly(slot: String, player: Dictionary, kind: String = "stone", immediate: bool = false) -> void:
	var hop: Variant = player.get("hop")
	if immediate: flights.erase(slot)
	if not hop is Array or (hop as Array).size() < 5:
		if not flights.has(slot): return
		var at := Vector2(float(player.x), float(player.z)) * 0.01
		var flight: Dictionary = flights[slot]
		if not flight.next.is_empty():
			if at.distance_to(flight.next.to) <= 0.02: _reach(flight.next, 1.0, true)
			else: flight.next = {}
		# Landed where the hop was going: the drawn hop comes down over the tick it takes, even as the
		# pip walks on. Anything else (a fall, a new start) drops it at once.
		var off := at.distance_to(flight.to)
		if flight.ended and off > LANDED_REACH or not flight.ended and off > 0.02: flights.erase(slot)
		elif not flight.ended: _reach(flight, 1.0, true)
		return
	var x_axis := int(hop[0]) != 0
	var across := float(player.z if x_axis else player.x)
	var tick := int(hop[2])
	var rise := 0 if hop.size() > 5 else HopPath.SQUAT_TICKS
	var air := maxi(HopPath.air_ticks(int(hop[3]), int(hop[4])), 1)
	var done := clampf(float(tick - rise) / float(air), 0.0, 1.0)
	var from := (Vector2(float(hop[3]), across) if x_axis else Vector2(across, float(hop[3]))) * 0.01
	var to := (Vector2(float(hop[4]), across) if x_axis else Vector2(across, float(hop[4]))) * 0.01
	if not FEEL.height.has(kind): kind = "stone"
	var flight: Dictionary = {}
	var last: Dictionary = flights.get(slot, {})
	# The same hop goes on; a new one (or a spring back) starts afresh.
	if not last.is_empty() and not last.ended and last.from == from and last.to == to: flight = last
	elif not last.is_empty() and last.ended and not last.next.is_empty() and last.next.from == from and last.next.to == to: flight = last.next
	if flight.is_empty():
		flight = {"from": from, "to": to, "kind": kind, "done": done, "was": done, "shown": done, "since": 0.0, "every": TICK, "ended": false, "next": {}}
		# The next hop begins while the drawn one is still coming down from the last: it waits its turn.
		if not last.is_empty() and last.ended: last.next = flight
		else: flights[slot] = flight
	else: _reach(flight, done, false)
	flight.squat = 0.0 if tick >= rise else float(tick + 1) / float(rise)

## A new snapshot of `flight`: it is `done` through (and `ended`, landed).
func _reach(flight: Dictionary, done: float, ended: bool) -> void:
	if float(flight.since) > 0.0: flight.every = clampf(float(flight.since), TICK * 0.1, TICK * 4.0)
	flight.was = flight.shown
	flight.done = done
	flight.since = 0.0
	if ended:
		flight.ended = true
		flight.squat = 0.0

## Sets `actor`'s hop (SpiritVisual.hop_lift, hop_crouch, hop_kind) from where it
## is drawn and, the frame its feet come back to a landing, tells it so
## (hop_landed): a world's pip (`slot`) only from the simulation's hop (fly()), so
## it never hops where the simulation does not; an ending's from its landings.
func apply(actor: Object, at: Vector2, slot: String = "", delta: float = 1.0 / 60.0) -> void:
	if flights.has(slot):
		_apply_flight(actor, slot, delta)
		return
	var now := _sample(at) if slot.is_empty() and not rows.is_empty() else Vector3.ZERO
	var was: float = actor.hop_lift
	actor.hop_squat = false
	actor.hop_busy = now.x > 0.0 or was > 0.0
	actor.hop_lift = now.x
	actor.hop_crouch = now.y if now.x <= 0.0 else 0.0
	if now.x > 0.0: actor.hop_kind = str(rows[int(now.z)].kind)
	elif was > 0.0: actor.hop_landed.emit(actor.hop_kind)

func _apply_flight(actor: Object, slot: String, delta: float) -> void:
	var flight: Dictionary = flights[slot]
	# Eased from where the drawn hop was to the latest snapshot over one tick's time, as the pip's walk is.
	flight.since = float(flight.since) + delta
	flight.shown = lerpf(float(flight.was), float(flight.done), clampf(float(flight.since) / float(flight.every), 0.0, 1.0))
	var done := float(flight.shown)
	var was: float = actor.hop_lift
	actor.hop_busy = true
	actor.hop_kind = str(flight.kind)
	# Squatting on the rim the body sinks as the ticks ask; in the air it follows the arc.
	actor.hop_crouch = lerpf(float(actor.hop_crouch), float(flight.squat), CROUCH_FOLLOW)
	actor.hop_squat = float(flight.squat) > 0.0
	actor.hop_lift = arc(done, float(FEEL.height[flight.kind])) if float(flight.squat) <= 0.0 else 0.0
	if bool(flight.ended) and done >= 1.0:
		actor.hop_lift = 0.0
		actor.hop_crouch = 0.0
		actor.hop_squat = false
		if flight.next.is_empty(): flights.erase(slot)
		else: flights[slot] = flight.next
		if was > 0.0: actor.hop_landed.emit(actor.hop_kind)

## The arc's height `done` (0 to 1) of the way through a hop whose top is `height` m: a
## ballistic parabola, its top flattened by FEEL.hang so the pip seems to hang there.
static func arc(done: float, height: float) -> float:
	var off := absf(2.0 * done - 1.0)
	return height * (1.0 - pow(off, 2.0 + 4.0 * float(FEEL.hang)))

## Test probe: (lift, crouch) at `at` without touching a pip.
func apply_probe(at: Vector2) -> Vector2:
	var found := _sample(at)
	return Vector2(found.x, found.y if found.x <= 0.0 else 0.0)

## (lift m, crouch 0 to 1, index of the row it is on) for a pip drawn at `at`.
func _sample(at: Vector2) -> Vector3:
	var best := Vector3.ZERO
	for row_index in range(rows.size()):
		var row: Dictionary = rows[row_index]
		var spots: Array = row.spots
		var reach := float(TYPES[row.kind].reach)
		for index in range(spots.size() - 1):
			var lifted := _arc(at, spots[index], spots[index + 1], float(FEEL.height[row.kind]), reach, CROUCH_ZONE)
			if lifted.x > best.x or (best.x <= 0.0 and lifted.y > best.y): best = Vector3(lifted.x, lifted.y, row_index)
	return best

## (lift, crouch) over the gap between landings `from` and `to`. Crouch is 1 at a rim
## and eases to 0 over `zone` m back along the landing.
static func _arc(at: Vector2, from: Dictionary, to: Dictionary, height: float, reach: float, zone: float) -> Vector2:
	var line: Vector2 = (to.at as Vector2) - (from.at as Vector2)
	var length := line.length()
	var start: float = float(from.radius)
	var end: float = length - float(to.radius)
	if length < 0.001 or end <= start: return Vector2.ZERO
	var offset: Vector2 = at - (from.at as Vector2)
	var along: float = offset.dot(line / length)
	if absf(offset.cross(line / length)) > reach: return Vector2.ZERO
	if along <= start: return Vector2(0.0, clampf(1.0 - (start - along) / zone, 0.0, 1.0) if along > start - zone else 0.0)
	if along >= end: return Vector2(0.0, clampf(1.0 - (along - end) / zone, 0.0, 1.0) if along < end + zone else 0.0)
	return Vector2(arc((along - start) / (end - start), height), 0.0)
