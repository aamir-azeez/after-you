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
## - A cabin on a wheel, a platform with "rim": {"centre_cm": [x, height], "turn"}: its stops hang on one circle that stands
##   upright along x, and its deck follows the circle between them, always level. "turn" 1 is the way from +x up over
##   the top, -1 the other, 0 whichever is shorter. It gets there at RIM_CM_A_SECOND along the circle, slowly at both
##   ends (rim_ticks, rim_done); set off again on its way, it rolls on without slowing.
##   With "winds": [{"when", "turn"}] in it, it is wound rather than sent: while a when holds, the cabin goes to the next
##   of its stops ("turn" 1, they are listed that way round) or the one before (-1), waits there RIM_REST_TICKS for
##   whoever gets on or off, and goes on. Let go, it still gets to the stop it is heading for and stays. Two whens that
##   pull opposite ways hold it still. A big wheel is one such platform a cabin, all with the same centre and winds, so
##   they keep their places on it (StageBlocks.big_wheel).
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
## - A pull, a selector with "moves": {value: [{"to": value, "when"?}]}. A press takes the first move from its value whose
##   when holds, else does nothing, so one pull can go forward, another back ("joined" keeps them on one value), and either
##   can wait for something (a lever, a switch). With "deck": a platform id, a press also does nothing while that deck is on
##   its way, and the live pip's does nothing while the friend's replay is about to step on or off it
##   (core/journey/simulation.gd _friend_boards). A press that does nothing says why in an event, never in the world. A
##   platform whose stops read that value is a cart (core/blocks/stage_blocks.gd rolling_deck).
## - A throw whose landing is an item spot on a platform's stop: thrown only while the deck stands there, and the item
##   comes down on the deck wherever that is by then, lies loose on it and rides along.
## - A lever with "once": true: worked once, it stays that way.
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
const RULES := OpenControls.PIECES_RULES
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
## How fast a cabin rides its wheel's rim, cm a second along it, and the ticks it takes to get going and to stop.
const RIM_CM_A_SECOND := 200
const RIM_EASE_TICKS := 20
## How long a wound wheel waits with its cabins at their stops before it goes on.
const RIM_REST_TICKS := 24
## Cosines of 0 to 90 degrees in ten thousandths: whole numbers, so every phone puts a cabin at the same cm.
const COSINES := [10000, 9998, 9994, 9986, 9976, 9962, 9945, 9925, 9903, 9877, 9848, 9816, 9781, 9744, 9703, 9659,
	9613, 9563, 9511, 9455, 9397, 9336, 9272, 9205, 9135, 9063, 8988, 8910, 8829, 8746, 8660, 8572,
	8480, 8387, 8290, 8192, 8090, 7986, 7880, 7771, 7660, 7547, 7431, 7314, 7193, 7071, 6947, 6820,
	6691, 6561, 6428, 6293, 6157, 6018, 5878, 5736, 5592, 5446, 5299, 5150, 5000, 4848, 4695, 4540,
	4384, 4226, 4067, 3907, 3746, 3584, 3420, 3256, 3090, 2924, 2756, 2588, 2419, 2250, 2079, 1908,
	1736, 1564, 1392, 1219, 1045, 872, 698, 523, 349, 175, 0]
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
		if stage.get("controls", []).any(func(control: Dictionary) -> bool: return control.has("moves")): found.append("pulls on %s" % stage.id)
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
			if platform.has("rim"): found.append_array(_rim_problems(platform, bridges).map(func(problem: String) -> String: return "%s: %s" % [stage.id, problem]))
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
		for control: Dictionary in stage.get("controls", []):
			if control.has("moves"): found.append_array(_move_problems(control, stage).map(func(problem: String) -> String: return "%s: %s" % [stage.id, problem]))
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

# --- A cabin on a wheel ("rim"). Angles are hundredths of a degree from +x, up over the top. ---

## The middle of deck `rect` at `height`, [x, height] cm from the wheel's centre.
static func rim_offset(rim: Dictionary, rect: Array, height: int) -> Vector2i:
	return Vector2i((int(rect[0]) + int(rect[2])) / 2 - int(rim.centre_cm[0]), height - int(rim.centre_cm[1]))

## The wheel's radius to `stop`, whole cm.
static func rim_radius(rim: Dictionary, stop: Dictionary) -> int:
	var off := rim_offset(rim, stop.rect_cm, int(stop.height_cm))
	return roundi(sqrt(float(off.length_squared())))

## The whole degree at which `stop` hangs on the wheel.
static func rim_angle(rim: Dictionary, stop: Dictionary) -> int:
	var off := rim_offset(rim, stop.rect_cm, int(stop.height_cm))
	var radius := rim_radius(rim, stop)
	var best := 0
	var nearest := 1 << 40
	for degree in range(360):
		var apart := (rim_point(radius, degree * 100) - off).length_squared()
		if apart >= nearest: continue
		nearest = apart
		best = degree * 100
	return best

## The point of a wheel of `radius` cm at `angle`, [x, height] cm from its centre.
static func rim_point(radius: int, angle: int) -> Vector2i:
	return Vector2i(_rounded(radius * _cosine(angle)), _rounded(radius * _cosine(angle - 9000)))

static func _rounded(value: int) -> int:
	return (value + (5000 if value >= 0 else -5000)) / 10000

## The cosine of `angle` in ten thousandths, straight between whole degrees.
static func _cosine(angle: int) -> int:
	var at := posmod(angle, 36000)
	if at > 18000: at = 36000 - at
	if at > 9000: return -_cosine(18000 - at)
	var degree := at / 100
	if degree >= 90: return 0
	return int(COSINES[degree]) + (int(COSINES[degree + 1]) - int(COSINES[degree])) * (at - degree * 100) / 100

## The way round from angle `from` to `to` on a wheel that turns `turn` (1, -1, or 0 for the shorter way), signed.
static func rim_sweep(from: int, to: int, turn: int) -> int:
	var ahead := posmod(to - from, 36000)
	if turn > 0 or (turn == 0 and ahead <= 18000): return ahead
	return ahead - 36000 if ahead > 0 else 0

## Ticks to go round `sweep` at `radius`; `rolling`: it is on its way already, and needs no time to get going.
static func rim_ticks(sweep: int, radius: int, rolling: bool) -> int:
	var length := deg_to_rad(absf(float(sweep)) / 100.0) * float(radius)
	return maxi(ceili(length * TICKS_A_SECOND / RIM_CM_A_SECOND) + (RIM_EASE_TICKS / 2 if rolling else RIM_EASE_TICKS), RIM_EASE_TICKS * 2)

## Where a ride of `sweep` is after `done` of its `ticks`: how much of it lies behind.
static func rim_done(sweep: int, done: int, ticks: int, rolling: bool) -> int:
	if done >= ticks: return sweep
	var lead := 0 if rolling else RIM_EASE_TICKS
	var whole := 2 * RIM_EASE_TICKS * ticks - RIM_EASE_TICKS * (lead + RIM_EASE_TICKS)
	var gone := done * done
	if done >= lead: gone = RIM_EASE_TICKS * lead + 2 * RIM_EASE_TICKS * (done - lead)
	if done > ticks - RIM_EASE_TICKS: gone = whole - (ticks - done) * (ticks - done)
	return sweep * gone / whole

## The ride of a cabin from stop `before` to `at` the way `turn` goes, where `deck` is the ride it is still on ({} at rest):
## {"angle": where it sets off, "sweep", "rolling", "done", "ticks", "rest": the ticks it then waits}.
static func rim_ride(rim: Dictionary, before: Dictionary, at: Dictionary, deck: Dictionary, turn: int) -> Dictionary:
	var angle := rim_angle(rim, before)
	if not deck.is_empty(): angle = int(deck.angle) + rim_done(int(deck.sweep), int(deck.done), int(deck.ticks), bool(deck.rolling))
	var sweep := rim_sweep(angle, rim_angle(rim, at), turn)
	var rolling := not deck.is_empty()
	return {"angle": posmod(angle, 36000), "sweep": sweep, "rolling": rolling, "done": 0, "ticks": rim_ticks(sweep, rim_radius(rim, at), rolling), "rest": RIM_REST_TICKS if rim.has("winds") else 0}

## Where a cabin on its ride `deck` to `stop` hangs now, [x, z, height] cm of its deck's corner.
static func rim_deck(rim: Dictionary, stop: Dictionary, deck: Dictionary) -> Array:
	var off := rim_offset(rim, stop.rect_cm, int(stop.height_cm))
	if int(deck.done) >= int(deck.ticks): return [int(stop.rect_cm[0]), int(stop.rect_cm[1]), int(stop.height_cm)]
	var point := rim_point(rim_radius(rim, stop), int(deck.angle) + rim_done(int(deck.sweep), int(deck.done), int(deck.ticks), bool(deck.rolling)))
	return [int(stop.rect_cm[0]) + point.x - off.x, int(stop.rect_cm[1]), int(stop.height_cm) + point.y - off.y]

static func _rim_problems(platform: Dictionary, bridges: Dictionary) -> Array[String]:
	var found: Array[String] = []
	var rim: Variant = platform.rim
	var id := str(platform.get("id", ""))
	if not rim is Dictionary or not rim.get("centre_cm") is Array or rim.centre_cm.size() != 2 or not int(rim.get("turn", 0)) in [-1, 0, 1]:
		found.append("platform %s rim must be {\"centre_cm\": [x, height], \"turn\": 1, -1 or 0}" % id)
		return found
	if rim.has("winds") and (not rim.winds is Array or rim.winds.any(func(wind: Variant) -> bool: return not wind is Dictionary or not wind.get("when") is Dictionary or not int(wind.get("turn", 0)) in [-1, 1])):
		found.append("platform %s winds must be [{\"when\", \"turn\": 1 or -1}]" % id)
	if platform.has("pivot_cm") or platform.has("tips"): found.append("platform %s is on a rim, so it neither turns on a post nor tips" % id)
	var stops: Array = platform.stops.filter(func(stop: Variant) -> bool: return bridges.has(str(stop))).map(func(stop: Variant) -> Dictionary: return bridges[str(stop)])
	for stop: Dictionary in stops:
		var off := rim_offset(rim, stop.rect_cm, int(stop.height_cm))
		var radius := rim_radius(rim, stops[0])
		if int(stop.rect_cm[1]) != int(stops[0].rect_cm[1]): found.append("platform %s stop %s is not in the wheel's plane" % [id, stop.id])
		elif radius < 1 or (rim_point(radius, rim_angle(rim, stop)) - off).length_squared() > 1: found.append("platform %s stop %s is not on its rim, at a whole degree" % [id, stop.id])
	return found

## A pull's moves run between its own values, and its deck is one of the stage's platforms.
static func _move_problems(control: Dictionary, stage: Dictionary) -> Array[String]:
	var found: Array[String] = []
	if not control.moves is Dictionary: return ["pull %s moves must be {value: [{\"to\", \"when\"?}]}" % control.id]
	for value: Variant in control.moves:
		if not value in control.values: found.append("pull %s moves from %s, not one of its values" % [control.id, value])
		for move: Variant in control.moves[value]:
			if not move is Dictionary or not move.get("to") in control.values: found.append("pull %s moves from %s to nowhere" % [control.id, value])
	if control.has("deck") and not stage.get("platforms", []).any(func(platform: Dictionary) -> bool: return str(platform.id) == str(control.deck)): found.append("pull %s waits for %s, not a platform" % [control.id, control.deck])
	return found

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
