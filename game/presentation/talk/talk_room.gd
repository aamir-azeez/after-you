extends RefCounted
## Who hides whom as a talk's camera sees them, and where a pip steps aside so nobody does. Only for show: it works on spots
## in the world and asks the turn nothing but where there is floor. No nodes, so it is checked without pictures.
## `stands`: id -> [where its feet are (m), how tall it is].
## A figure is this much of its height to each side: a pip's head is nearly as wide as the pip is tall.
const HALF := 0.39
## Heads may touch, no more: a face turned to the other has an eye at its very edge. Two hide each other when the nearer one covers
## more than this much of the farther one's face, which starts this far up it.
const HIDDEN := 0.01
## More than this much of a face behind somebody is no graze: it is gone behind them. A turn of the camera counts that so many
## times over besides, so it never trades a post before a face for one who talks right behind another.
const BURIED := 0.15
const BURIED_WORSE := 2
const FACE_FROM := 0.4
## Nobody steps closer to anybody than this (m): as near as two pips come to rest side by side at a goal.
const APART := 0.67
## Something this near (m) to the middle of a pip or a character is in it.
const BODY := 0.42
## Two pips nearer than this (m) stand in each other: nearer than a bonk ever lets them, but both at a goal's one spot.
const INSIDE := 0.5
## They part this far (m) at least, so one who leans to the other is not in it again.
const ROOM := 0.88
const STEPS := [0.45, 0.6, 0.75, 0.9, 1.1, 1.35]
## Sideways first, then toward the camera: [share across, share toward].
const WAYS := [[1.0, 0.0], [-1.0, 0.0], [0.7, 0.7], [-0.7, 0.7], [0.4, 0.9], [-0.4, 0.9], [0.0, 1.0]]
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

## How much of the farther one's face the nearer of two figures, each [feet, tall], covers.
static func _share(one: Array, other: Array, yaw: float, pitch: float) -> float:
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var nearer := (one[0] as Vector3).dot(back) >= (other[0] as Vector3).dot(back)
	var front: Array = one if nearer else other
	var behind: Array = other if nearer else one
	var face := covers(behind[0], behind[1], yaw, pitch).grow_side(SIDE_TOP, -FACE_FROM * float(behind[1]) * cos(pitch))
	return shared(face, covers(front[0], front[1], yaw, pitch))

## Every pair that hides one another, as [id, id].
static func hidden(stands: Dictionary, yaw: float, pitch: float) -> Array:
	var found: Array = []
	var ids := stands.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			if _share(stands[ids[i]], stands[ids[j]], yaw, pitch) > HIDDEN: found.append([ids[i], ids[j]])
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
## it can stand there. `open`: (id, spot) -> whether nothing of the level is before its face there. `clear`: (id, spot) -> whether
## nothing stands on that spot; whoever has something in it steps out. `out`: who steps for what is before it alone; the others
## take such a spot when they step anyway. Whoever no spot frees stays put.
static func steps(stands: Dictionary, movable: Array, yaw: float, pitch: float, floor_at: Callable, open: Callable = Callable(), out: Array = [], clear: Callable = Callable()) -> Dictionary:
	var now := stands.duplicate()
	var moved := {}
	for id: String in movable:
		if not now.has(id): continue
		var hides := hidden(now, yaw, pitch).any(func(pair: Array) -> bool: return id in pair)
		var stuck: bool = clear.is_valid() and not clear.call(id, now[id][0])
		if not hides and not stuck and not id in out: continue
		var to: Variant = _spot(now, id, yaw, pitch, floor_at, both(open, clear))
		if to == null and hides and open.is_valid(): to = _spot(now, id, yaw, pitch, floor_at, clear)
		if to == null: continue
		moved[id] = to
		now[id] = [to, now[id][1]]
	return moved

## Two of `stands` moved at once: id -> its spot, the shortest way for both that leaves nobody hidden, {} for none. `open`, `clear`:
## as for steps(), though one may stay where the view as it is hides it. `seen`: ({id: spot}) -> whether both are seen then.
static func together(stands: Dictionary, ids: Array, yaw: float, pitch: float, floor_at: Callable, open: Callable, clear: Callable, seen: Callable) -> Dictionary:
	var free := both(open, clear)
	var spots := ids.map(func(id: String) -> Array:
		var at: Vector3 = stands[id][0]
		var found := _around(at, yaw).filter(func(to: Vector3) -> bool: return free.call(id, to) and _walkable(id, at, to, floor_at))
		if not clear.is_valid() or clear.call(id, at): found.push_front(at)
		return found)
	var pairs: Array = []
	var between := _flat(stands[ids[0]][0] - stands[ids[1]][0])
	for one: Vector3 in spots[0]:
		for other: Vector3 in spots[1]:
			# Never past each other.
			if _flat(one - other).length() >= APART and _flat(one - other).dot(between) > 0.0: pairs.append([one.distance_to(stands[ids[0]][0]) + other.distance_to(stands[ids[1]][0]), {ids[0]: one, ids[1]: other}])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for pair: Array in pairs:
		var now := stands.duplicate()
		for id: String in ids: now[id] = [pair[1][id], stands[id][1]]
		if hidden(now, yaw, pitch).is_empty() and seen.call(pair[1]): return pair[1]
	return {}

## The spots a step away from `at`, the nearest first.
static func _around(at: Vector3, yaw: float) -> Array:
	var across := Vector3(cos(yaw), 0, -sin(yaw))
	var toward := Vector3(sin(yaw), 0, cos(yaw))
	var found: Array = []
	for far: float in STEPS:
		for way: Array in WAYS: found.append(at + (across * float(way[0]) + toward * float(way[1])).normalized() * far)
	return found

## One question of two (id, spot) -> bool, either of which may be none.
static func both(one: Callable, other: Callable) -> Callable:
	if not one.is_valid(): return other
	if not other.is_valid(): return one
	return func(id: String, spot: Vector3) -> bool: return one.call(id, spot) and other.call(id, spot)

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
	for to: Vector3 in _around(at, yaw):
		if stands.keys().any(func(other: String) -> bool: return other != id and _flat(to - stands[other][0]).length() < apart): continue
		var free := true
		for other: String in stands:
			if other != id and (_through(at, to, stands[other][0]) or _share([to, stands[id][1]], stands[other], yaw, pitch) > HIDDEN): free = false
		if free and (not open.is_valid() or open.call(id, to)) and _walkable(id, at, to, floor_at): return to
	return null

## Whether the way `from` one spot `to` another goes through somebody at `other`, and not only out of it.
static func _through(from: Vector3, to: Vector3, other: Vector3) -> bool:
	var body := _flat(other)
	var near := Geometry2D.get_closest_point_to_segment(body, _flat(from), _flat(to)).distance_to(body)
	return near < INSIDE and near < _flat(from).distance_to(body) - 0.01

static func _walkable(id: String, from: Vector3, to: Vector3, floor_at: Callable) -> bool:
	var looks := int(ceil(from.distance_to(to) / STRIDE))
	for index in range(1, looks + 1):
		if not floor_at.call(id, from.lerp(to, float(index) / looks)): return false
	return true

## The camera's yaw with nobody hidden, or with the fewest: its own when that is as good as any. `covered`: (yaw) -> how many
## faces something of the level stands in front of from there (a post, a prop). `of`: whose view it is, [] for everybody's: two
## who stand somewhere else don't turn it.
static func turned(stands: Dictionary, yaw: float, pitch: float, covered: Callable = Callable(), of: Array = []) -> float:
	var hides := func(to: float) -> int:
		var count := int(covered.call(to)) if covered.is_valid() else 0
		for pair: Array in hidden(stands, to, pitch):
			if of.is_empty() or pair[0] in of or pair[1] in of: count += 1 + (BURIED_WORSE if _share(stands[pair[0]], stands[pair[1]], to, pitch) > BURIED else 0)
		return count
	var best := yaw
	var least: int = hides.call(yaw)
	for turn: float in TURNS:
		if least == 0: break
		var count: int = hides.call(yaw + deg_to_rad(turn))
		if count < least:
			least = count
			best = yaw + deg_to_rad(turn)
	return best
