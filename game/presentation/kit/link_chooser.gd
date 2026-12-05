extends RefCounted
## World kit: which real link joins a control to what it moves, and when none
## does. For every control-to-crossing pair kit/control_links.gd asks choose():
## from the stage's real geometry (distance, a clear straight line, water or an
## empty drop under it, no walkway across it, what the control is drawn as) it picks
##   "crank": the control is already a winch (its lever "winch", selector
##            "rope_wheel", pad "crank" or "crank_board" look): its own drum or
##            wheel winds a thick rope that runs, over a sheave post where long,
##            to an iron eye fixed on the crossing it hauls;
##   "pipe":  a pipe along the way the router finds over the stage's surfaces, only
##            where a fair share of that way runs over water or a gap, or under a
##            deck, never across open floor: it ends in a collar on its control and on
##            what it moves, or goes into the water or the wall, and a bead runs along
##            it while the control is used;
##   "glow":  every other pair. No line is laid at all: a soft strip on the floor
##            lights up along the control's way to what it moves, while the control
##            is used (the route over the floors is kept for it). The reason is
##            recorded.
## A real link is chosen only when the straight run is short (LINK_MAX), long enough
## to be worth a rope (WINCH_MIN), over water or an empty drop (never across floor
## people walk), and kit/control_links.gd keeps it only when it crosses no other
## link and no other control already reaches the same crossing. Rods and loose
## ropes between stakes are gone: a rope always leaves a drum and ends on an eye.
## The looks (colours) are the "link" slot's styles (kit/control_links.gd
## LOOKS), so a theme restyles them; a new level needs no code of its own.
## Presentation only: nothing here feeds the simulation.

const LinkRoute = preload("res://presentation/kit/link_route.gd")

const PIPE := "pipe"
const STYLES := ["crank", PIPE]
const GLOW := "glow"
## A pipe is laid only along a way of which at least this share of its length is not
## on a floor's top or a wall: over water or a gap, or under a deck (kit/control_links.gd
## way_stats "wet"). Never across open floor, and a way that only drops down a wall
## and runs along floors is no pipe.
const PIPE_WET_MIN := 0.25
## Where a pipe meets its control or what it moves it may lie on the floor this many
## metres (m) in one stretch (a stub into the wall or the water); a longer way across
## walkable floor is no pipe, only the rings.
const PIPE_STUB_MAX := 1.0
## The longest straight run a real link is laid for (m): a few metres, so a link
## stays a small thing beside its control.
const LINK_MAX := 4.0
## At least this share of a real link's run lies over water or an empty drop.
const WET_SHARE := 0.5
## A glow lays a floor strip only along a short, nearly straight way: its route is at
## most STRIP_MAX_ROUTE metres and at most STRIP_MAX_RATIO times the straight line
## between its ends. A longer or winding way gets no strip, only the lit rings at
## the control and at what it moves (the target cue). The one place for these limits.
const STRIP_MAX_ROUTE := 4.0
const STRIP_MAX_RATIO := 1.3
## The piece styles that are a winch, by control slot (content/dressing/prop_styles.gd),
## with how high over the floor a rope leaves the drum or wheel rim (m): the lever
## winch's drum (kit/pieces/lever.gd DRUM_Y less its coil), the rope wheel's rim
## (selector.gd ROPE_WHEEL_AT less most of its radius) and a pad's crank.
const WINCH_STYLES := {"lever": {"winch": 0.42}, "selector": {"rope_wheel": 0.45}, "pad": {"crank": 0.35, "crank_board": 0.35}}
## The line is sampled this often (m), keeping this far (m) clear of each end.
const STEP := 0.1
const ENDS := 0.35
## A floor within this height (m) of the line counts as under it, and a gap
## this long (m) between floors (an edge and its wall) does not break it.
const SAME_FLOOR := 0.35
const EDGE_GAP := 0.4
## Within this far (m) of either end the marks and plaques that crowd a control and a
## crossing are no obstacle (a drawn mesh always is).
const MARKS := 0.9
## A drawn mesh whose top is this low (m) over the floor is flat ground, no obstacle.
const STANDS := 0.035

## Why no real link is laid (the vocabulary the guard reads).
const R_BLOCKED := "a prop or wall lies across the straight line"
const R_WALK := "the straight line crosses a bridge or stair people walk"
const R_FAR := "the run is longer than a link is laid"
const R_PLAIN := "the control has no drum or wheel for a rope"
const R_DRY := "the straight line lies over floor people walk, not over water or a drop"
const R_CROSS := "a link here would cross another link"
const R_SHARED := "another control's link already reaches this crossing"
const R_SHORT := "the run is too short for a winch's rope"
const R_SPOT := "an item spot has no eye for a rope"
const REASONS := [R_BLOCKED, R_WALK, R_FAR, R_PLAIN, R_DRY, R_CROSS, R_SHARED, R_SHORT, R_SPOT]
## A winch's rope needs this much run (m) to read as a rope.
const WINCH_MIN := 1.2

## What lies along the straight line from `a` to `b` (floor-run points):
## {"clear", "wet" (water or an empty drop under part of it), "walk" (a crossing's deck under
## it), "blocked" (a prop or wall), "length", "rise"}. `owner` is
## the control, whose own parts are no obstacle; `skip` the target crossing's
## rect (Rect2 or null), which the line may end in.
static func facts(router: LinkRoute, a: Vector3, b: Vector3, owner: String, skip: Variant) -> Dictionary:
	var found := {"detail": "", "clear": true, "wet": false, "walk": false, "blocked": false, "length": a.distance_to(b), "rise": absf(b.y - a.y), "wet_share": 0.0}
	var flat := Vector2(b.x - a.x, b.z - a.z)
	var span := flat.length()
	var steps := maxi(1, int(ceil(span / STEP)))
	var low := minf(a.y, b.y)
	var high := maxf(a.y, b.y)
	var gap := 0.0
	var seen := 0
	var over := 0
	# A thing standing at either end (the control's own mark, the crossing's end
	# mark) is what the link ends at, not an obstacle.
	var ends: Dictionary = {}
	for at_block in range(router.blocks.size()):
		for end: Vector3 in [a, b]:
			if _holds(router.blocks[at_block], Vector2(end.x, end.z), 0.2): ends[at_block] = true
	for index in range(steps + 1):
		var t := float(index) / float(steps)
		var at := Vector2(a.x, a.z) + flat * t
		var from_end := minf(span * t, span * (1.0 - t))
		if from_end < ENDS: continue
		var crowded := from_end < MARKS
		var wet: bool = router.water.is_valid() and not (router.water.call(at) as Dictionary).is_empty()
		var floor_here := false
		for floor: Dictionary in router.floors:
			var y := float(floor.y)
			if y < low - SAME_FLOOR or y > high + SAME_FLOOR: continue
			for piece: Rect2 in floor.pieces:
				if piece.grow(0.05).has_point(at): floor_here = true
		seen += 1
		if wet and not floor_here: found.wet = true
		if floor_here: gap = 0.0
		elif not wet:
			gap += STEP
			if gap > EDGE_GAP: found.wet = true
		if not floor_here and (wet or gap > EDGE_GAP): over += 1
		for crossing: Dictionary in router.crossings:
			var rect: Rect2 = crossing.rect
			if rect.has_point(at) and not (skip is Rect2 and (skip as Rect2).grow(0.05).has_point(at)):
				found.walk = true
				if found.detail.is_empty(): found.detail = "crossing at %s" % at
		for at_block in range(router.blocks.size()):
			var block: Dictionary = router.blocks[at_block]
			# Marks and plaques crowd the ends; a drawn mesh (low and high) is always solid.
			if (ends.has(at_block) or crowded) and not block.has("low"): continue
			if str(block.get("owner", "")) == owner and not owner.is_empty(): continue
			if block.has("y") and (float(block.y) < low - SAME_FLOOR or float(block.y) > high + SAME_FLOOR): continue
			if block.has("low") and (float(block.high) < low + STANDS or float(block.low) > high + 0.5): continue
			if bool(block.get("wet", false)) and not wet: continue
			if _holds(block, at, 0.0):
				found.blocked = true
				if found.detail.is_empty(): found.detail = "block %s at %s y %s %s r %s" % [block.get("owner", ""), at, block.get("y", "-"), block.get("rect", block.get("centre", "")), block.get("radius", "-")]
	found.wet_share = float(over) / float(maxi(1, seen))
	found.clear = not (found.blocked or found.walk)
	return found

## Whether `block` (a rect, or a centre and radius) holds `at`, grown by `grow`.
static func _holds(block: Dictionary, at: Vector2, grow: float) -> bool:
	if block.has("rect"): return (block.rect as Rect2).grow(grow).has_point(at)
	if block.has("centre"): return (block.centre as Vector2).distance_to(at) <= float(block.radius) + grow
	return false

## The link for a straight run with `facts`: {"style", "reason"}, the style
## GLOW (and a reason) when none fits. `spot`: the target is an item spot (a
## bucket, a raft or a lift's hook), not a crossing. `winch`: the control is
## drawn as a winch.
static func choose(f: Dictionary, spot: bool, winch: bool) -> Dictionary:
	if bool(f.blocked): return {"style": GLOW, "reason": R_BLOCKED}
	if bool(f.walk): return {"style": GLOW, "reason": R_WALK}
	var length: float = f.length
	if length > LINK_MAX: return {"style": GLOW, "reason": R_FAR}
	if spot: return {"style": GLOW, "reason": R_SPOT}
	if not winch: return {"style": GLOW, "reason": R_PLAIN}
	if length < WINCH_MIN: return {"style": GLOW, "reason": R_SHORT}
	if float(f.wet_share) < WET_SHARE: return {"style": GLOW, "reason": R_DRY}
	return {"style": "crank", "reason": ""}

## How high a rope leaves control slot `slot` drawn in piece style `style`
## (0 when it is no winch).
static func winch_height(slot: String, style: String) -> float:
	return float(WINCH_STYLES.get(slot, {}).get(style, 0.0))

## Whether a way with `stats` (control_links.gd way_stats) is laid as a pipe: it
## runs a fair share of its length over water or a gap, or under a deck, and no
## stretch of it lies on open floor longer than a short stub (PIPE_STUB_MAX).
## `wet_min`: the link style's own share (control_links.gd LOOKS "wet_min"), PIPE_WET_MIN
## when it names none: a marsh style lays a pipe only where most of the way is water.
static func pipe_fits(stats: Dictionary, wet_min: float = PIPE_WET_MIN) -> bool:
	return float(stats.wet) >= wet_min and float(stats.get("run", 0.0)) <= PIPE_STUB_MAX

## Whether a glow along a way of `route` metres between two ends `straight` metres
## apart lays a strip (see STRIP_MAX_ROUTE); otherwise only its rings show.
static func strip_fits(route: float, straight: float) -> bool:
	return route <= STRIP_MAX_ROUTE and route <= maxf(straight, 0.001) * STRIP_MAX_RATIO
