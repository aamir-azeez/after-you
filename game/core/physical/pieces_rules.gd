extends RefCounted
## The new pieces of The Falls and Fog Marsh (rules 20, open_controls.gd
## PIECES_RULES_VERSION): the tide rules with open controls and open turns
## (19) plus these, all read from the stage or its crossings, none adding state
## of its own (the server's checkpoint keeps its four mechanisms):
## - "not" in a gate's `when` (core/journey/seven_mechanisms.gd), so a lit fog
##   lantern's pump can flood a low path.
## - Moving platforms, the stage's "platforms": [{"id", "stops": [bridge ids]}].
##   Each stop is a crossing of one size opened by its own gate; the platform
##   stands at the stop whose gate holds (where it stood when none or several
##   do). When it moves, whoever stands on the old stop rides to the same spot
##   on the new one, the live pip and the friend's replay alike (both walk one
##   world, runtime.gd). A carried item put
##   down on the stop a platform stands at rides the same way, and is picked
##   up again at whichever stop it reaches (carried_items.gd). Stops never
##   close slowly. The weight lift and the raft on a rope wheel are platforms
##   (core/blocks/stage_blocks.gd). The deck itself travels to its stop at
##   its own pace (deck_ticks), from wherever it is when it turns; a pip steps
##   between a deck and anything else only while the deck stands within a
##   step (Navigation.STEP_CM) of where the pip steps from or to, so riders
##   stay on until it gets there and nobody boards a deck still a storey up.
## - A swing span, a platform with "pivot_cm": [x, z]: its deck turns on a post
##   at the pivot, so each stop is the first turned a quarter, a half or three
##   quarters about it (quarters), the riders and the items on it turn with it,
##   and it gets there at SWING_DEGREES_A_SECOND the shorter way round
##   (swing_ticks; a half turn goes the way whose quarter pose stands clear of
##   every floor, swing_way). Nobody steps on or off until it is there.
## - Sinking stones, the stage's "sinking": [bridge ids]: a stone holds one
##   pip; the second to step on pushes it under and the turn ends drowned.
## - One way stairs, a stair with "one_way": "up" (the pull-up rope
##   ladder; core/cooperative/navigation.gd): a pip may climb one
##   but never go down it.
## - A wheel ride's car, a lift platform with "tips": its top stop's id (the
##   wheel_ride block): a pip has WHEEL_STAY_TICKS standing on the car at rest at
##   the top to step off. After that the wheel carries the car on over the top,
##   WHEEL_TIP_DEGREES of its turn (wheel_tip_ticks), nobody can step off, and
##   the pip tips into the water below, the turn ending as a drowning does
##   (core/journey/simulation.gd _advance_tips). Ticks only, so the live pip
##   and the friend's replay tip at the same tick.
## The carried pipsport (train/new-pieces-carry) adds to these same rules, and
## so does the swinging bucket (core/physical/swings.gd), the one piece with a
## state of its own: a beat counter kept in the world, never in a checkpoint.
## - Light pieces (core/physical/light_pieces.gd): a selector that steers light
##   ("optics") and lamps lit only while a when holds ("lit_when"), beside
##   Conservatory's mirrors and receivers.
## Shared by the engine, the catalogs, the blocks and the level tools; it
## preloads only open_turns.gd, so a catalog may preload it.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const Swings = preload("res://core/physical/swings.gd")
## Loaded where used, so a catalog preloading this still loads only the two above.
const LIGHT_PIECES := "res://core/physical/light_pieces.gd"
const RULES := [OpenControls.PIECES_RULES_VERSION]
## How fast a deck travels, cm a second: a lift (its stops share a rectangle)
## and a raft. The world draws its decks at the same pace (kit/new_pieces.gd).
const LIFT_CM_A_SECOND := 80
## A wheel ride's car at rest at its top lets a pip stand 1.5 s (ticks) before the
## wheel carries it on, then turns it this many degrees over the top before the
## pip tips off. The rim the car hangs from is this far from the axle, cm
## (kit/pieces/lift.gd WHEEL_FIN), so the car goes over at the lift's pace.
const WHEEL_STAY_TICKS := 45
const WHEEL_TIP_DEGREES := 30
const WHEEL_RIM_CM := 160
const RAFT_CM_A_SECOND := 160
## How fast a swing span turns on its post, degrees a second. The world turns
## its deck at the same pace (kit/pieces/swing_span.gd).
const SWING_DEGREES_A_SECOND := 90
## The simulation's ticks a second (runtime.gd TICK_RATE).
const TICKS_A_SECOND := 30

## Whether rules `version` play the new pieces.
static func on(version: int) -> bool:
	return version in RULES

## Whether `definition` pins the new pieces.
static func pinned(definition: Dictionary) -> bool:
	var declared: Variant = definition.get("simulation_version")
	return (declared is int or declared is float) and on(int(declared))

## `level` on open turns (OpenTurns.pin, caps per stage) with the new pieces.
## Changes and returns `level`.
static func pin(level: Dictionary, caps: Dictionary) -> Dictionary:
	OpenTurns.pin(level, caps)
	level.simulation_version = OpenControls.PIECES_RULES_VERSION
	return level

## What in `level` needs the new pieces: each stage's platforms and sinking
## stones, a one way stair, a "not" in any gate or goal, light pieces. [] when
## none.
static func uses(level: Dictionary) -> Array:
	var found: Array = []
	for stair: Dictionary in level.get("stairs", []):
		if stair.has("one_way"): found.append("one way stair %s" % stair.id)
	found.append_array(Swings.uses(level))
	for stage: Dictionary in level.get("stages", []):
		for key: String in ["platforms", "sinking"]:
			if not stage.get(key, []).is_empty(): found.append("%s on %s" % [key, stage.id])
		if LazyScripts.fetch(LIGHT_PIECES).declared(stage): found.append("light on %s" % stage.id)
		var trees: Array = [stage.get("goal_policy", {}).get("when", {})]
		for gate: Dictionary in stage.get("gates", []): trees.append(gate.get("when", {}))
		for tree: Variant in trees:
			if tree is Dictionary and _has_not(tree):
				found.append("not on %s" % stage.id)
				break
	return found

## Shapes the engine relies on, by stage: every platform's stops are distinct
## bridges of one size each opened by a gate, every sinking stone is a bridge,
## every one way stair says "up", and the light is sound
## (LightPieces.problems). [] when sound.
static func problems(level: Dictionary) -> Array:
	var found: Array = LazyScripts.fetch(LIGHT_PIECES).problems(level)
	var bridges: Dictionary = {}
	for bridge: Dictionary in level.get("bridges", []): bridges[bridge.id] = bridge
	for stair: Dictionary in level.get("stairs", []):
		if stair.has("one_way") and str(stair.one_way) != "up": found.append("stair %s: one_way must be \"up\"" % stair.id)
	for stage: Dictionary in level.get("stages", []):
		var gated: Dictionary = {}
		for gate: Dictionary in stage.get("gates", []): gated[str(gate.get("route_id", ""))] = true
		var seen: Dictionary = {}
		for platform: Variant in stage.get("platforms", []):
			if not platform is Dictionary or not platform.get("stops") is Array or platform.stops.size() < 2:
				found.append("%s: a platform needs an id and two stops or more" % stage.id)
				continue
			var size: Variant = null
			var swing: bool = platform.has("pivot_cm")
			if swing and not (platform.pivot_cm is Array and platform.pivot_cm.size() == 2):
				found.append("%s: platform %s pivot_cm must be [x, z]" % [stage.id, platform.get("id", "")])
				continue
			var first: Variant = null
			for stop: Variant in platform.stops:
				var id := str(stop)
				if not bridges.has(id): found.append("%s: platform %s stop %s is not a bridge" % [stage.id, platform.get("id", ""), id])
				elif seen.has(id): found.append("%s: stop %s is in two platforms or twice" % [stage.id, id])
				elif not gated.has(id): found.append("%s: platform %s stop %s has no gate" % [stage.id, platform.get("id", ""), id])
				else:
					var rect: Array = bridges[id].rect_cm
					var span := Vector2i(int(rect[2]) - int(rect[0]), int(rect[3]) - int(rect[1]))
					if size == null:
						size = span
						first = rect
					elif swing:
						if quarters(platform.pivot_cm, first, rect) <= 0: found.append("%s: swing %s stop %s is not its first stop turned about the pivot" % [stage.id, platform.get("id", ""), id])
					elif span != size: found.append("%s: platform %s stops differ in size" % [stage.id, platform.get("id", "")])
				seen[id] = true
			if platform.has("tips") and (not str(platform.tips) in platform.stops.map(func(stop: Variant) -> String: return str(stop)) or size == null):
				found.append("%s: platform %s tips at a stop it does not have" % [stage.id, platform.get("id", "")])
		for stone: Variant in stage.get("sinking", []):
			if not bridges.has(str(stone)): found.append("%s: sinking stone %s is not a bridge" % [stage.id, stone])
	found.append_array(Swings.problems(level))
	return found

## Ticks a deck takes from `from` to `to` ([x, z, height] cm, a stop's
## corner), at least one when they differ. `pace`: its own cm a second (a platform's "pace_cm"), else its kind's.
static func deck_ticks(from: Array, to: Array, lift: bool, pace: int = 0) -> int:
	var x := int(to[0]) - int(from[0])
	var z := int(to[1]) - int(from[1])
	var y := int(to[2]) - int(from[2])
	var length := sqrt(float(x * x + z * z + y * y))
	return ceili(length * TICKS_A_SECOND / (pace if pace > 0 else LIFT_CM_A_SECOND if lift else RAFT_CM_A_SECOND))

## Ticks the wheel takes to carry a car over the top, WHEEL_TIP_DEGREES of its
## turn along the rim at the lift's pace; the pip tips off on the last.
static func wheel_tip_ticks() -> int:
	return ceili(deg_to_rad(float(WHEEL_TIP_DEGREES)) * float(WHEEL_RIM_CM) * TICKS_A_SECOND / LIFT_CM_A_SECOND)

## How many quarter turns (1 to 3, the way +x turns toward +z) about `pivot`
## ([x, z] cm) carry rect `from` onto rect `to` ([x0, z0, x1, z1] cm): 0 for
## the same rect, -1 when no turn does.
static func quarters(pivot: Array, from: Array, to: Array) -> int:
	var goal: Array = Array(to).map(func(value: Variant) -> int: return int(value))
	for turn in range(4):
		if turned_rect(from, pivot, turn) == goal: return turn
	return -1

## Rect `rect` turned `turn` quarters about `pivot`, [x0, z0, x1, z1] cm.
static func turned_rect(rect: Array, pivot: Array, turn: int) -> Array:
	var a := turned_point(Vector2i(int(rect[0]), int(rect[1])), pivot, turn)
	var b := turned_point(Vector2i(int(rect[2]), int(rect[3])), pivot, turn)
	return [mini(a.x, b.x), mini(a.y, b.y), maxi(a.x, b.x), maxi(a.y, b.y)]

## Point `at` (x, z cm) turned `turn` quarters about `pivot`.
static func turned_point(at: Vector2i, pivot: Array, turn: int) -> Vector2i:
	var centre := Vector2i(int(pivot[0]), int(pivot[1]))
	var offset := at - centre
	for step in range(posmod(turn, 4)): offset = Vector2i(-offset.y, offset.x)
	return centre + offset

## Ticks a swing span takes to turn `turn` quarters, the shorter way round.
static func swing_ticks(turn: int) -> int:
	var steps := posmod(turn, 4)
	return ceili(float(mini(steps, 4 - steps) * 90) * TICKS_A_SECOND / SWING_DEGREES_A_SECOND)

## The way a swing span turns from stop rect `from` to `to`, signed quarters
## the shorter way round. A half turn goes the way whose quarter pose overlaps
## none of `floors` (rects): +2 unless only that way is blocked. The world's
## choice only; the simulation needs just the ticks.
static func swing_way(pivot: Array, from: Array, to: Array, floors: Array) -> int:
	var turn := quarters(pivot, from, to)
	if turn == 1: return 1
	if turn == 3: return -1
	if turn != 2: return 0
	var ahead := _overlaps_any(turned_rect(from, pivot, 1), floors)
	var behind := _overlaps_any(turned_rect(from, pivot, 3), floors)
	return -2 if ahead and not behind else 2

static func _overlaps_any(rect: Array, floors: Array) -> bool:
	for floor: Array in floors:
		if int(rect[0]) < int(floor[2]) and int(floor[0]) < int(rect[2]) and int(rect[1]) < int(floor[3]) and int(floor[1]) < int(rect[3]): return true
	return false

## Where a deck travelling `done` of `ticks` from `from` to `to` stands now.
static func deck_at(from: Array, to: Array, done: int, ticks: int) -> Array:
	if done >= ticks: return to.duplicate()
	var at: Array = []
	for axis in range(3): at.append(int(from[axis]) + (int(to[axis]) - int(from[axis])) * done / ticks)
	return at

## The platform `route` is a stop of on `stage`, or {}.
static func platform_of(stage: Dictionary, route: String) -> Dictionary:
	for platform: Dictionary in stage.get("platforms", []):
		if route in platform.get("stops", []): return platform
	return {}

static func _has_not(tree: Dictionary) -> bool:
	if tree.has("not"): return true
	for key: String in ["all", "any"]:
		for child: Variant in tree.get(key, []):
			if child is Dictionary and _has_not(child): return true
	return false
