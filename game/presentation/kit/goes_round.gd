extends RefCounted
## A drawn pip and somebody who stands where it walks (a level's characters, kit/talker.gd "body"): it stops at them, and once it
## has somewhere to be past them it goes round, on the side that has floor. Whoever stands there never moves. Presentation
## only: the engine, recordings and every fingerprint have nobody there. Worked out from where the pip was drawn last, so live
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

## Where a pip drawn at `from`, about to be drawn at `next` on its way to `target`, is drawn instead. `stands`: [[where, how far
## its body reaches]]; `floored`: (spot) -> whether a pip is drawn on a floor there.
static func past(from: Vector3, next: Vector3, target: Vector3, stands: Array, delta: float, floored: Callable) -> Vector3:
	if from.distance_to(target) > PUT: return next
	for each: Array in stands:
		var at: Vector3 = each[0]
		var room := float(each[1]) + PIP
		if absf(from.y - at.y) > TALL or absf(next.y - at.y) > TALL: continue
		var was := Vector2(from.x - at.x, from.z - at.z)
		if was.length() > room + NEAR: continue
		var to := Vector2(next.x - at.x, next.z - at.z)
		var step := minf(was.distance_to(to), FAST * delta)
		to = was.move_toward(to, step)
		if to.length() < room: to = _round(was, Vector2(target.x - at.x, target.z - at.z), room, step, at, floored)
		next = Vector3(at.x + to.x, next.y, at.z + to.y)
	return next

## A step of `step` metres round, from `was` to the side `target` is on; both from the middle of whoever stands there.
static func _round(was: Vector2, target: Vector2, room: float, step: float, at: Vector3, floored: Callable) -> Vector2:
	var angle := was.angle() if was.length() > 0.01 else 0.0
	var turn := angle_difference(angle, target.angle()) if target.length() > 0.01 else 0.0
	if not _open(angle, turn, room, at, floored):
		var other := turn - signf(turn) * TAU
		# With no way round either, it stays where it stopped while its place is in there, and goes by when it is past.
		if _open(angle, other, room, at, floored): turn = other
		elif target.length() < room: turn = 0.0
		else: return was.move_toward(target, step)
	# Straight at them it waits: which way is only known once its place is off to a side.
	return Vector2.from_angle(angle + clampf(turn, -step / room, step / room)) * maxf(minf(room, was.length() + step), 0.0)

static func _open(angle: float, turn: float, room: float, at: Vector3, floored: Callable) -> bool:
	var looks := ceili(absf(turn) / LOOKS)
	for look in range(1, looks + 1):
		var spot := Vector2.from_angle(angle + turn * look / looks) * room
		if not floored.call(at + Vector3(spot.x, 0.0, spot.y)): return false
	return true
