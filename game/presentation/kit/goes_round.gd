extends RefCounted
## A drawn pip and what stands where it walks (a level's characters, kit/talker.gd "body", the posts of a bell or a rope bridge, a
## winch, an item on the floor): it stops at it, and once it has somewhere to be past it it goes round, on the side that has
## floor. Whatever stands there never moves. Presentation only: the engine, recordings and every fingerprint have nothing there. Worked out from where the pip was drawn last, so live
## play, a turn played back and a replay share it.

const PIP := preload("res://services/ending_way.gd").PIP
## The quickest it goes round or catches up after (m/s), how near somebody that holds
## for (m past their room), how much higher or lower they no longer meet, and how far apart the way round is looked at (radians).
const FAST := 4.6
const NEAR := 0.5
const TALL := 1.0
const LOOKS := 0.3
## A pip this far (m) from where it should be was put there, it did not walk.
const PUT := 2.0
## A pip whose place is within this (the cosine) of the way a post lets it in, as it is itself, comes in there, and no nearer than this
## share of the way.
const INWARD := 0.8
const LET_IN := 0.9

## Where a pip drawn at `from`, about to be drawn at `next` on its way to `target`, is drawn instead. `stands`: [[where, how far
## its body reaches]], for a post right beside a spot for pips also the way there from it (Vector2): on that side a pip stands as
## near as its place is, and for a post of a gate narrower than a pip the way to its other post (Vector2): whoever walks in
## between the two keeps its line, it has nowhere to swerve to; for a wide thing how many times as far it reaches along x and
## along z (Vector2): a pip goes round it as round an oval. `floored`: (spot) -> whether a pip is drawn on a floor there.
static func past(from: Vector3, next: Vector3, target: Vector3, stands: Array, delta: float, floored: Callable) -> Vector3:
	if from.distance_to(target) > PUT: return next
	for each: Array in stands:
		var at: Vector3 = each[0]
		var room := float(each[1]) + PIP
		if absf(from.y - at.y) > TALL or absf(next.y - at.y) > TALL: continue
		var wide: Vector2 = each[4] if each.size() > 4 else Vector2.ONE
		var was := Vector2(from.x - at.x, from.z - at.z) / wide
		if was.length() > room + NEAR: continue
		var to := Vector2(next.x - at.x, next.z - at.z) / wide
		var off := Vector2(target.x - at.x, target.z - at.z) / wide
		if each.size() > 3 and _between(was, each[3]) and _between(off, each[3]): continue
		if each.size() > 2 and _inward(was, each[2]) and _inward(off, each[2]): room = clampf(off.length(), minf((each[2] as Vector2).length() * LET_IN, room), room)
		var step := minf(was.distance_to(to), FAST * delta)
		to = was.move_toward(to, step)
		# One who is in there already (it set the item down) walks straight out.
		if to.length() < room and to.length() < was.length(): to = _round(was, off, room, step, at, floored, wide)
		to *= wide
		next = Vector3(at.x + to.x, next.y, at.z + to.y)
	return next

## Whether `off` (from one post) lies on a line that runs between it and the post `gap` away.
static func _between(off: Vector2, gap: Vector2) -> bool:
	var along := off.dot(gap)
	return along > 0.0 and along < gap.length_squared()

static func _inward(off: Vector2, way: Vector2) -> bool:
	return off.dot(way) > off.length() * way.length() * INWARD

## A step of `step` metres round, from `was` to the side `target` is on; both from the middle of whoever stands there.
static func _round(was: Vector2, target: Vector2, room: float, step: float, at: Vector3, floored: Callable, wide: Vector2) -> Vector2:
	var angle := was.angle() if was.length() > 0.01 else 0.0
	var turn := angle_difference(angle, target.angle()) if target.length() > 0.01 else 0.0
	if not _open(angle, turn, room, at, floored, wide):
		var other := turn - signf(turn) * TAU
		# With no way round either, it stays where it stopped while its place is in there, and goes by when it is past.
		if _open(angle, other, room, at, floored, wide): turn = other
		elif target.length() < room: turn = 0.0
		else: return was.move_toward(target, step)
	# Straight at them it waits: which way is only known once its place is off to a side.
	return Vector2.from_angle(angle + clampf(turn, -step / room, step / room)) * maxf(minf(room, was.length() + step), 0.0)

static func _open(angle: float, turn: float, room: float, at: Vector3, floored: Callable, wide: Vector2) -> bool:
	var looks := ceili(absf(turn) / LOOKS)
	for look in range(1, looks + 1):
		var spot := Vector2.from_angle(angle + turn * look / looks) * room * wide
		if not floored.call(at + Vector3(spot.x, 0.0, spot.y)): return false
	return true
