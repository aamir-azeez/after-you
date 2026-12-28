extends RefCounted
## Who hides whom as a talk's camera sees them, and where a pip steps aside so nobody does. Only for show: it works on spots
## in the world and asks the turn nothing but where there is floor. No nodes, so it is checked without pictures.
## `stands`: id -> [where its feet are (m), how tall it is].
## A figure is this much of its height to each side: a pip's head is nearly as wide as the pip is tall.
const HALF := 0.39
## Heads may graze, never a face behind one: two hide each other when the nearer one covers more than this much of the
## farther one's face, which starts this far up it.
const HIDDEN := 0.08
const FACE_FROM := 0.4
## Nobody steps closer to anybody than this (m).
const APART := 0.75
## Something this near (m) to the middle of a pip or a character is in it.
const BODY := 0.42
## Two pips nearer than this (m) stand in each other: nearer than a bonk ever lets them, but both at a goal's one spot.
const INSIDE := 0.5
## They part this far (m) at least, so one who leans to the other is not in it again.
const ROOM := 0.88
const STEPS := [0.45, 0.6, 0.75, 0.9, 1.1, 1.35]
## Sideways first, then toward the camera: [share across, share toward].
const WAYS := [[1.0, 0.0], [-1.0, 0.0], [0.7, 0.7], [-0.7, 0.7], [0.0, 1.0]]
## How far round the camera goes when nobody can step (degrees).
const TURNS := [20.0, -20.0, 35.0, -35.0, 50.0, -50.0, 65.0, -65.0]
## A way is walked in looks this far apart (m), so a step never crosses a gap.
const STRIDE := 0.1

## What a figure covers in the camera's own plane (m): across, and up the screen.
static func covers(at: Vector3, tall: float, yaw: float, pitch: float) -> Rect2:
	var across := Vector3(cos(yaw), 0, -sin(yaw))
	var up := Vector3(-sin(yaw) * sin(pitch), cos(pitch), -cos(yaw) * sin(pitch))
	return Rect2(at.dot(across) - tall * HALF, at.dot(up), tall * HALF * 2.0, tall * cos(pitch))

static func shared(a: Rect2, b: Rect2) -> float:
	var both := a.intersection(b)
	return both.get_area() / maxf(minf(a.get_area(), b.get_area()), 0.001)

## Whether one of two figures, each [feet, tall], covers the other's face.
static func _hides(one: Array, other: Array, yaw: float, pitch: float) -> bool:
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var nearer := (one[0] as Vector3).dot(back) >= (other[0] as Vector3).dot(back)
	var front: Array = one if nearer else other
	var behind: Array = other if nearer else one
	var face := covers(behind[0], behind[1], yaw, pitch).grow_side(SIDE_TOP, -FACE_FROM * float(behind[1]) * cos(pitch))
	return shared(face, covers(front[0], front[1], yaw, pitch)) > HIDDEN

## Every pair that hides one another, as [id, id].
static func hidden(stands: Dictionary, yaw: float, pitch: float) -> Array:
	var found: Array = []
	var ids := stands.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			if _hides(stands[ids[i]], stands[ids[j]], yaw, pitch): found.append([ids[i], ids[j]])
	return found

## How far (m) somebody at `from` who turns to `aims`, one after the other, has nobody of `bodies` ahead: the near side of the
## closest one on the way.
static func ahead(from: Vector3, aims: Array, bodies: Array) -> float:
	var free := INF
	var first := _flat(aims[0] - from).angle()
	var turn := wrapf(_flat(aims[-1] - from).angle() - first, -PI, PI)
	for body: Vector3 in bodies:
		var away := _flat(body - from)
		var past := wrapf(away.angle() - first, -PI, PI)
		# 0 inside the turn, else how far round from its nearer end.
		var off := absf(past - clampf(past, minf(turn, 0.0), maxf(turn, 0.0)))
		if off < PI * 0.5 and away.length() * sin(off) < BODY: free = minf(free, away.length() - BODY)
	return free

static func _flat(away: Vector3) -> Vector2:
	return Vector2(away.x, away.z)

## id -> the spot it steps to. `movable`: who may step, the first asked first (the live pip). `floor_at`: (id, spot) -> whether
## it can stand there. `open`: (id, spot) -> whether nothing of the level is before its face there. `out`: who steps for that
## alone; the others take such a spot when they step anyway. Whoever no spot frees stays put.
static func steps(stands: Dictionary, movable: Array, yaw: float, pitch: float, floor_at: Callable, open: Callable = Callable(), out: Array = []) -> Dictionary:
	var now := stands.duplicate()
	var moved := {}
	for id: String in movable:
		if not now.has(id): continue
		var hides := hidden(now, yaw, pitch).any(func(pair: Array) -> bool: return id in pair)
		if not hides and not id in out: continue
		var to: Variant = _spot(now, id, yaw, pitch, floor_at, open)
		if to == null and hides and open.is_valid(): to = _spot(now, id, yaw, pitch, floor_at, Callable())
		if to == null: continue
		moved[id] = to
		now[id] = [to, now[id][1]]
	return moved

## Two pips (`stands`) who stand in each other, parted: the first of `movable` with room goes a step aside. id -> its spot, {} when
## they don't, or when neither can. `open`: (id, spot) -> whether nothing stands on that spot.
static func parted(stands: Dictionary, movable: Array, yaw: float, pitch: float, floor_at: Callable, open: Callable = Callable()) -> Dictionary:
	if stands.size() < 2 or _flat(stands.values()[0][0] - stands.values()[1][0]).length() >= INSIDE: return {}
	for id: String in movable:
		var to: Variant = _spot(stands, id, yaw, pitch, floor_at, open, ROOM)
		if to != null: return {id: to}
	return {}

static func _spot(stands: Dictionary, id: String, yaw: float, pitch: float, floor_at: Callable, open: Callable, apart: float = APART) -> Variant:
	var at: Vector3 = stands[id][0]
	var across := Vector3(cos(yaw), 0, -sin(yaw))
	var toward := Vector3(sin(yaw), 0, cos(yaw))
	for far: float in STEPS:
		for way: Array in WAYS:
			var to := at + (across * float(way[0]) + toward * float(way[1])).normalized() * far
			if stands.keys().any(func(other: String) -> bool: return other != id and (Vector2(to.x, to.z) - Vector2(stands[other][0].x, stands[other][0].z)).length() < apart): continue
			var free := true
			for other: String in stands:
				if other != id and _hides([to, stands[id][1]], stands[other], yaw, pitch): free = false
			if free and (not open.is_valid() or open.call(id, to)) and _walkable(id, at, to, floor_at): return to
	return null

static func _walkable(id: String, from: Vector3, to: Vector3, floor_at: Callable) -> bool:
	var looks := int(ceil(from.distance_to(to) / STRIDE))
	for index in range(1, looks + 1):
		if not floor_at.call(id, from.lerp(to, float(index) / looks)): return false
	return true

## The camera's yaw with nobody hidden, or with the fewest: its own when that is as good as any. `covered`: (yaw) -> how many
## faces something of the level stands in front of from there (a post, a prop). `of`: whose view it is, [] for everybody's: two
## who stand somewhere else don't turn it.
static func turned(stands: Dictionary, yaw: float, pitch: float, covered: Callable = Callable(), of: Array = []) -> float:
	var hides := func(to: float) -> int: return hidden(stands, to, pitch).filter(func(pair: Array) -> bool: return of.is_empty() or pair[0] in of or pair[1] in of).size() + (int(covered.call(to)) if covered.is_valid() else 0)
	var best := yaw
	var least: int = hides.call(yaw)
	for turn: float in TURNS:
		if least == 0: break
		var count: int = hides.call(yaw + deg_to_rad(turn))
		if count < least:
			least = count
			best = yaw + deg_to_rad(turn)
	return best
