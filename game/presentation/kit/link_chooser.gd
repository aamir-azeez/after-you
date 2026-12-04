extends RefCounted
## World kit: which real link joins a control to what it moves. For every
## control-to-crossing pair kit/control_links.gd asks choose(): from the
## stage's real geometry (distance, height change, a clear straight line,
## water or a walk path under it, what the target is) it picks
##   "rod":   a short level run, an iron rod in two timber guides;
##   "chain": a longer level run over dry floor, a chain lying along it;
##   "rope":  a taut rope between two stakes, over water or an empty drop, or
##            to an item spot
##            (a bucket, a raft, a lift's hook);
##   "crank": a run that climbs or drops, a hand winch at the crossing with a
##            rope running to an iron cleat at the control;
##   "chain" along the way: no straight line, but the way over the floors is
##            short enough to lie a chain along it (and down a wall, and
##            across the water's bed);
##   "pipe":  only when none of these fits; the reason is recorded.
## The looks (colours) are the "link" slot's styles (kit/control_links.gd
## LOOKS), so a theme restyles them; a new level needs no code of its own.
##
## The crank's look (a squat winch with a big bare drum on two posts, a rope
## running to an iron cleat) is the one the owner approved on
## train/tide-lever-looks (02-tide-lever-looks.png).
## Presentation only: nothing here feeds the simulation.

const LinkRoute = preload("res://presentation/kit/link_route.gd")

const STYLES := ["rod", "chain", "rope", "crank"]
## The longest straight run each style is laid for (m): a rod, a chain along
## dry floor, and a rope or crank (strung or hauled).
const ROD_MAX := 2.4
const CHAIN_MAX := 8.0
const STRING_MAX := 8.0
## A chain follows the way over the floors up to this long (m).
const WAY_MAX := 20.0
## A height change this big (m) between the two ends takes a crank.
const RISE := 0.25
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

## Why a pipe is left (the vocabulary the guard reads).
const R_BLOCKED := "a prop or wall lies across the straight line"
const R_WALK := "the straight line crosses a bridge or stair people walk"
const R_FAR := "the run is longer than a rope or chain is laid"
const R_WAY := "no clear straight line, and the way round is longer than a chain follows"
const REASONS := [R_BLOCKED, R_WALK, R_FAR, R_WAY]

## What lies along the straight line from `a` to `b` (floor-run points):
## {"clear", "wet" (water or an empty drop under part of it), "walk" (a crossing's deck under
## it), "blocked" (a prop or wall), "length", "rise"}. `owner` is
## the control, whose own parts are no obstacle; `skip` the target crossing's
## rect (Rect2 or null), which the line may end in.
static func facts(router: LinkRoute, a: Vector3, b: Vector3, owner: String, skip: Variant) -> Dictionary:
	var found := {"detail": "", "clear": true, "wet": false, "walk": false, "blocked": false, "length": a.distance_to(b), "rise": absf(b.y - a.y)}
	var flat := Vector2(b.x - a.x, b.z - a.z)
	var span := flat.length()
	var steps := maxi(1, int(ceil(span / STEP)))
	var low := minf(a.y, b.y)
	var high := maxf(a.y, b.y)
	var gap := 0.0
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
		if wet and not floor_here: found.wet = true
		if floor_here: gap = 0.0
		elif not wet:
			gap += STEP
			if gap > EDGE_GAP: found.wet = true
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
	found.clear = not (found.blocked or found.walk)
	return found

## Whether `block` (a rect, or a centre and radius) holds `at`, grown by `grow`.
static func _holds(block: Dictionary, at: Vector2, grow: float) -> bool:
	if block.has("rect"): return (block.rect as Rect2).grow(grow).has_point(at)
	if block.has("centre"): return (block.centre as Vector2).distance_to(at) <= float(block.radius) + grow
	return false

## The link for a straight run with `facts`: {"style", "reason"}, the style ""
## (and a reason) when none fits straight. `spot`: the target is an item spot
## (a bucket, a raft or a lift's hook), not a crossing.
static func choose(f: Dictionary, spot: bool) -> Dictionary:
	if bool(f.blocked): return {"style": "", "reason": R_BLOCKED}
	if bool(f.walk): return {"style": "", "reason": R_WALK}
	var length: float = f.length
	if length > STRING_MAX: return {"style": "", "reason": R_FAR}
	if spot: return {"style": "rope", "reason": ""}
	if float(f.rise) >= RISE: return {"style": "crank", "reason": ""}
	if bool(f.wet): return {"style": "rope", "reason": ""}  # strung across, stake to stake
	if length <= ROD_MAX: return {"style": "rod", "reason": ""}
	return {"style": "chain", "reason": ""}

## What a run that is not straight becomes: a chain along its way when short
## enough (a crank, its rope along the way, where the way climbs or drops
## `rise` metres), else a pipe.
static func choose_way(way_length: float, rise: float, why: String) -> Dictionary:
	if way_length > WAY_MAX: return {"style": "pipe", "reason": R_FAR if why == R_FAR else R_WAY}
	return {"style": "crank" if rise >= RISE else "chain", "reason": ""}
