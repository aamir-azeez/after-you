extends RefCounted
## The way a pip or a character walks in a scene (services/ending_scene.gd "walk" and "actor"): straight where nothing is in
## the way, else round it by the shortest way with floor under it. Every scene has it, so its data names only where somebody
## goes; "via" stays for a way of its own. What stands about comes from the level's own data (presentation/island_world.gd
## walk_blocks()), who else is there from the scene. Somebody who walks to a thing, or away from it, goes straight.
##
## A block: {"rect": Rect2 of its foot in metres, "round": bool, "low", "high": metres}.

## Room for the walker's own middle past what it goes round (m), and what is too low or too high over its feet to be in the way.
const ROOM := 0.36
## The room where there is no way round with that much: sideways between two posts.
const TIGHT := 0.24
## How far a pip's body reaches (m).
const PIP := 0.34
const STEP := 0.14
const HEAD := 0.85
## The corners a round thing is gone round by, and how often more is found in the way of the way found.
const CORNERS := 8
const TRIES := 6

var blocks: Array = []
## (spot) -> whether it can be walked on; a way that starts or ends off every floor (a jetty of the scene's own) is not asked.
var floored: Callable

## Somebody who stands at `at` and reaches `body` metres round.
static func somebody(at: Vector3, body: float) -> Dictionary:
	return {"rect": Rect2(at.x - body, at.z - body, body * 2.0, body * 2.0), "round": true, "low": at.y, "high": at.y + 1.0}

## Whether a pip can stand at `at` with none of `blocks` in its body.
static func clear(all: Array, at: Vector3) -> bool:
	return not all.any(func(block: Dictionary) -> bool: return _stands(block, at.y, at.y) and Geometry2D.is_point_in_polygon(_flat(at), _shape(block, PIP)))

## Whether `block` is in the way between two heights: neither underfoot nor overhead.
static func _stands(block: Dictionary, one: float, other: float) -> bool:
	return float(block.high) >= minf(one, other) + STEP and float(block.low) <= maxf(one, other) + HEAD

## The points from `from` to `to`, `to` the last of them. `also`: more blocks, for this way alone.
func stops(from: Vector3, to: Vector3, also: Array = []) -> Array[Vector3]:
	for room: float in [ROOM, TIGHT]:
		var found := _past(from, to, also, room)
		if not found.is_empty(): return found
	return [to]

## The same with `room` kept; [] for no way.
func _past(from: Vector3, to: Vector3, also: Array, most: float) -> Array[Vector3]:
	var near: Array[PackedVector2Array] = []
	for block: Dictionary in blocks + also:
		if not _stands(block, from.y, to.y): continue
		# Whoever starts or stops close to it goes past it as close as that.
		var room := minf(most, minf(_off(block, from), _off(block, to)) - 0.02)
		if room > 0.0: near.append(_shape(block, room))
	var found: Array[Vector3] = [to]
	var inside: Array[PackedVector2Array] = []
	for _try in TRIES:
		var more := false
		var place := from
		for stop: Vector3 in found:
			for shape: PackedVector2Array in near:
				if shape in inside or not _crosses(_flat(place), _flat(stop), shape): continue
				inside.append(shape)
				more = true
			place = stop
		if not more: return found
		found = _round(from, to, inside)
		if found.is_empty(): return []
	return found

## The shortest way by the corners of `shapes`; [] for none.
func _round(from: Vector3, to: Vector3, shapes: Array[PackedVector2Array]) -> Array[Vector3]:
	var ask := floored.is_valid() and bool(floored.call(from)) and bool(floored.call(to))
	var spots: Array[Vector3] = [from, to]
	for shape: PackedVector2Array in shapes:
		for corner: Vector2 in shape:
			var along := clampf((corner - _flat(from)).dot(_flat(to) - _flat(from)) / maxf(_flat(from).distance_squared_to(_flat(to)), 0.0001), 0.0, 1.0)
			var spot := Vector3(corner.x, lerpf(from.y, to.y, along), corner.y)
			if shapes.any(func(other: PackedVector2Array) -> bool: return other != shape and Geometry2D.is_point_in_polygon(corner, other)): continue
			if not ask or floored.call(spot): spots.append(spot)
	var far: Array[float] = []
	var by: Array[int] = []
	var open: Array[int] = []
	for index in spots.size():
		far.append(0.0 if index == 0 else INF)
		by.append(-1)
		open.append(index)
	while not open.is_empty():
		var here: int = open[0]
		for index: int in open:
			if far[index] < far[here]: here = index
		if far[here] == INF: return []
		if here == 1: break
		open.erase(here)
		for index: int in open:
			var there := far[here] + spots[here].distance_to(spots[index])
			if there >= far[index] or shapes.any(func(shape: PackedVector2Array) -> bool: return _crosses(_flat(spots[here]), _flat(spots[index]), shape)): continue
			far[index] = there
			by[index] = here
	var found: Array[Vector3] = []
	var at := 1
	while at > 0:
		found.push_front(spots[at])
		at = by[at]
	return found

## The outline to keep out of round `block`, a walker's `room` included.
static func _shape(block: Dictionary, room: float = ROOM) -> PackedVector2Array:
	var rect: Rect2 = block.rect
	if not bool(block.get("round", false)):
		var grown := rect.grow(room)
		return PackedVector2Array([grown.position, Vector2(grown.end.x, grown.position.y), grown.end, Vector2(grown.position.x, grown.end.y)])
	var found := PackedVector2Array()
	for corner in CORNERS:
		var way := Vector2.from_angle(TAU * (corner + 0.5) / CORNERS)
		found.append(rect.get_center() + way * (rect.size * 0.5 + Vector2.ONE * room) / cos(PI / CORNERS))
	return found

## How far `at` is from the edge of `block`, less than 0 in it.
static func _off(block: Dictionary, at: Vector3) -> float:
	var rect: Rect2 = block.rect
	var away := (_flat(at) - rect.get_center()).abs()
	if bool(block.get("round", false)): return away.length() * cos(PI / CORNERS) - maxf(rect.size.x, rect.size.y) * 0.5
	var past := away - rect.size * 0.5
	return maxf(past.x, past.y)

## Whether the way from `from` to `to` goes through `shape`, not only along its edge.
static func _crosses(from: Vector2, to: Vector2, shape: PackedVector2Array) -> bool:
	for piece: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([from, to]), shape):
		var middle := (piece[0] + piece[-1]) * 0.5
		if piece[0].distance_to(piece[-1]) > 0.02 and not _on_edge(middle, shape): return true
	return false

static func _on_edge(at: Vector2, shape: PackedVector2Array) -> bool:
	for index in shape.size():
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, shape[index], shape[(index + 1) % shape.size()])) < 0.005: return true
	return false

static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)
