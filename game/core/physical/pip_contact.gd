extends RefCounted
## Pips bonk: the one rule for two pips' bodies, for every open turns level under
## the rules that have it (open_controls.gd BONK_RULES). Whole centimetres, two pips, no world of its own:
## runtime.gd holds the pips and asks here (its "Pips bonk" part), so live play,
## the friend's replay, memories, checks and replays all agree.
##
## The friend's replay always gets its way (it is the past: a turn is recorded
## as inputs, so a step it could not take would send the rest of it elsewhere).
## Only the live pip gives way:
## - it walks into its friend: a bonk, and it stops there, no slide and no push;
## - its friend walks into it where two pips fit: it steps aside, or stays and
##   is squeezed past where nowhere is free (never off an edge, or off the pad
##   or the goal half it stands on);
## - where the floor has no room for two to pass, whatever piece it is, or as its
##   friend comes onto its stepping stone or log: it is knocked off, and the turn
##   ends as any fall does.
## What a friend could not walk through in its own turn (the live pip standing
## there) it does not walk through in its replay either: a played turn keeps the
## steps each bonk cut (runtime.gd walk_cuts), and the replay walks just as far.
const OpenControls = preload("res://core/physical/open_controls.gd")
const Navigation = preload("res://core/cooperative/navigation.gd")
## How near (cm) two pips' centres come: the drawn torsos touch. Under the hand
## over's reach (carried_items.gd HAND_REACH_CM), so a pip still hands over.
const BODY_CM := 52
## Half the way a pip needs to itself (cm): one further than this to the side of
## the line another walks is out of its way.
const SHOULDER_CM := 36
## A walker's footing (runtime.gd PLAYER_RADIUS).
const FOOT_CM := 12
## A floor narrower than this has no room for two pips to pass (spans). At this width
## a pip can always stand clear, wherever on it the other walks.
const PASS_CM := 2 * (SHOULDER_CM + FOOT_CM)
## How far (cm) a pip steps aside in a tick, a little faster than a walk.
const ASIDE_CM := 10
## How far apart (cm) the pips part before they can bonk again.
const PART_CM := BODY_CM + 16
## The ways out from a spot, in sixteenths, east and near the axis first: two pips a stage
## opens inside each other are put apart on the first clear one (runtime.gd _clear_spot).
const WAYS: Array[Vector2i] = [Vector2i(16, 0), Vector2i(15, 6), Vector2i(15, -6), Vector2i(11, 11), Vector2i(11, -11), Vector2i(6, 15), Vector2i(6, -15), Vector2i(0, 16), Vector2i(0, -16),
	Vector2i(-6, 15), Vector2i(-6, -15), Vector2i(-11, 11), Vector2i(-11, -11), Vector2i(-15, 6), Vector2i(-15, -6), Vector2i(-16, 0)]
## How far out it looks (cm: past a body and across a goal's plate), and by how much at a time.
const WAYS_OUT_CM := 120
const WAYS_STEP_CM := 4
## Further than any floor goes on (cm).
const LONG_WAY_CM := 1 << 20
## Floors this near in height (cm) are one floor (navigation.gd STEP_CM).
const LEVEL_CM := 2

## Whether pips bonk under rules `version`.
static func on(version: int) -> bool:
	return version in OpenControls.BONK_RULES

static func at(pip: Dictionary) -> Vector2i:
	return Vector2i(int(pip.x), int(pip.z))

static func near(a: Dictionary, b: Dictionary, reach: int) -> bool:
	return at(a).distance_squared_to(at(b)) < reach * reach

## Whether a pip stepping from `from` to `to` on its way `heading` walks into one
## at `other`: closer than two bodies, closing in, and not clear to the side.
static func meets(from: Vector2i, to: Vector2i, heading: Vector2i, other: Vector2i) -> bool:
	var after := to.distance_squared_to(other)
	return after < BODY_CM * BODY_CM and after < from.distance_squared_to(other) and in_lane(to, heading, other)

## Whether `other` stands in the way of a pip at `from` that walks `heading`: nearer
## to the line than a shoulder.
static func in_lane(from: Vector2i, heading: Vector2i, other: Vector2i) -> bool:
	var side := across(from, heading, other)
	return side * side < SHOULDER_CM * SHOULDER_CM * heading.length_squared()

## How far `other` is to the side of the line from `from` along `heading`, times
## heading's length (positive to one side, negative to the other).
static func across(from: Vector2i, heading: Vector2i, other: Vector2i) -> int:
	var gap := other - from
	return heading.x * gap.y - heading.y * gap.x

## Whether two pips' heights can touch: one floor, or a slope between them.
static func level_with(a: Dictionary, b: Dictionary, slopes: Dictionary) -> bool:
	if str(a.surface_id) == str(b.surface_id): return true
	var apart := absi(int(a.height) - int(b.height))
	return apart <= LEVEL_CM or (apart < BODY_CM and (slopes.has(str(a.surface_id)) or slopes.has(str(b.surface_id))))

## The floor `slot`'s pip can walk on straight through where it stands, as [low, high]
## along x and along z (cm, the floors' own edges): its floor and each open one that goes
## on from it at its height. The one answer to how narrow a place is, whatever pieces it is
## made of (is_narrow). Nobody falls off beside a bench or a rock, so what stands on a floor
## does not count. An end PASS_CM or more away is far enough, so it looks no further.
static func spans(level: Dictionary, routes: Dictionary, pip: Dictionary, slot: String) -> Array[Vector2i]:
	var here := at(pip)
	var near_by := Rect2i(here - Vector2i(PASS_CM, PASS_CM), Vector2i(PASS_CM, PASS_CM) * 2)
	var floors: Array = level.islands.filter(func(floor: Dictionary) -> bool: return _touches(near_by, floor.rect_cm))
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		if bool(routes.get(route.id, false)) and Navigation._owns(route, slot) and _touches(near_by, route.rect_cm): floors.append(route)
	var found: Array[Vector2i] = []
	for axis in range(2):
		var low := here[axis] - LONG_WAY_CM
		var high := here[axis] + LONG_WAY_CM
		# A footing needs floor under its middle and both its sides.
		for side: int in [-FOOT_CM, 0, FOOT_CM]:
			low = maxi(low, _reach(floors, here, int(pip.height), axis, side, -1))
			high = mini(high, _reach(floors, here, int(pip.height), axis, side, 1))
		found.append(Vector2i(low, high))
	return found

## Whether two pips can't pass across `span` (one of spans()).
static func is_narrow(span: Vector2i) -> bool:
	return span.y - span.x < PASS_CM

## How far along `axis` toward `way` the floors go on from `here`, on the line `side` cm beside it.
static func _reach(floors: Array, here: Vector2i, height: int, axis: int, side: int, way: int) -> int:
	var point := here
	point[1 - axis] += side
	var grown := true
	while grown and absi(point[axis] - here[axis]) < PASS_CM:
		grown = false
		for floor: Dictionary in floors:
			var rect: Array = floor.rect_cm
			var end := int(rect[axis + 2] if way > 0 else rect[axis])
			if (end - point[axis]) * way <= 0 or not Navigation.inside(point, rect) or absi(_height(floor, point) - height) > FOOT_CM + 1: continue
			point[axis] = end
			height = _height(floor, point)
			grown = true
	return point[axis]

static func _height(floor: Dictionary, point: Vector2i) -> int:
	return Navigation.stair_height(floor, point) if floor.has("from_height_cm") else int(floor.height_cm)

static func _touches(area: Rect2i, rect: Array) -> bool:
	return int(rect[0]) <= area.end.x and int(rect[2]) >= area.position.x and int(rect[1]) <= area.end.y and int(rect[3]) >= area.position.y

static func slopes(level: Dictionary) -> Dictionary:
	var found: Dictionary = {}
	for stair: Dictionary in level.get("stairs", []): found[str(stair.id)] = true
	return found

## The step (cm) that takes a pip `aside` (across()'s sign and size) clear of the
## line `heading`, to side `side` (1 or -1).
static func clear_step(heading: Vector2i, aside: int, side: int) -> Vector2i:
	var length := Vector2(heading).length()
	var needed := float(SHOULDER_CM) + 1.0 - float(aside * side) / length
	var step := Vector2(-heading.y, heading.x) / length * float(side) * needed
	return Vector2i(roundi(step.x), roundi(step.y))
