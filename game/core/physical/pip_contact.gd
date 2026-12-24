extends RefCounted
## Pips bonk: the one rule for two pips' bodies, for every open turns level whose
## definition says so (FIELD). Whole centimetres, two pips, no world of its own:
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
## - on a narrow crossing, or as its friend comes onto its stepping stone or log:
##   it is knocked off, and the turn ends as any fall does.
## What a friend could not walk through in its own turn (the live pip standing
## there) it does not walk through in its replay either: a played turn keeps the
## steps each bonk cut (runtime.gd walk_cuts), and the replay walks just as far.
const OpenControls = preload("res://core/physical/open_controls.gd")
## The definition's field: true plays these rules.
const FIELD := "pips_bonk"
## How near (cm) two pips' centres come: the drawn torsos touch. Under the hand
## over's reach (carried_items.gd HAND_REACH_CM), so a pip still hands over.
const BODY_CM := 52
## Half the way a pip needs to itself (cm): one further than this to the side of
## the line another walks is out of its way.
const SHOULDER_CM := 36
## A walker's footing (runtime.gd PLAYER_RADIUS).
const FOOT_CM := 12
## A crossing narrower than this has no room for two pips to pass. At this width
## a pip can always stand clear, wherever on the crossing the other walks.
const PASS_CM := 2 * (SHOULDER_CM + FOOT_CM)
## How far (cm) a pip steps aside in a tick, a little faster than a walk.
const ASIDE_CM := 10
## How far apart (cm) the pips part before they can bonk again.
const PART_CM := BODY_CM + 16
## The ways out from a spot, in sixteenths, east and near the axis first: two pips
## inside each other are put apart on the first clear one (runtime.gd _clear_spot).
const WAYS: Array[Vector2i] = [Vector2i(16, 0), Vector2i(15, 6), Vector2i(15, -6), Vector2i(11, 11), Vector2i(11, -11), Vector2i(6, 15), Vector2i(6, -15), Vector2i(0, 16), Vector2i(0, -16),
	Vector2i(-6, 15), Vector2i(-6, -15), Vector2i(-11, 11), Vector2i(-11, -11), Vector2i(-15, 6), Vector2i(-15, -6), Vector2i(-16, 0)]
## How far out it looks (cm: past a body and across a goal's plate), and by how much at a time.
const WAYS_OUT_CM := 120
const WAYS_STEP_CM := 4
## Floors this near in height (cm) are one floor (navigation.gd STEP_CM).
const LEVEL_CM := 2

## `level` with bodies its pips bonk into. Changes and returns `level`.
static func pin(level: Dictionary) -> Dictionary:
	level[FIELD] = true
	return level

static func pinned(definition: Dictionary) -> bool:
	return definition.get(FIELD, false) == true

## Whether `definition` plays them (only under open turns).
static func on(definition: Dictionary, version: int) -> bool:
	return pinned(definition) and version in OpenControls.OPEN_TURNS_RULES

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

## The width (cm) of the way across `route` (a bridge or a stair).
static func width_cm(route: Dictionary) -> int:
	var rect: Array = route.rect_cm
	var x := int(rect[2]) - int(rect[0])
	var z := int(rect[3]) - int(rect[1])
	if route.has("axis"): return z if str(route.axis) == "x" else x
	return mini(x, z)

## Which way (0 x, 1 z) a pip crosses `route`.
static func run_axis(route: Dictionary) -> int:
	if route.has("axis"): return 0 if str(route.axis) == "x" else 1
	var rect: Array = route.rect_cm
	return 0 if int(rect[2]) - int(rect[0]) >= int(rect[3]) - int(rect[1]) else 1

## Whether `route` has no room for two pips to pass.
static func narrow(route: Dictionary) -> bool:
	return width_cm(route) < PASS_CM

## `level`'s crossings two pips cannot pass on (id -> which way they run), its hop
## rows left out (hop_path.gd: there it is one pip a stone, however wide).
static func narrow_routes(level: Dictionary) -> Dictionary:
	var found: Dictionary = {}
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		if not route.has("hop") and narrow(route): found[str(route.id)] = run_axis(route)
	return found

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
