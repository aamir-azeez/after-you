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
##   "glow":  every other pair (the name the bakes keep). Nothing is drawn: the pair's
##            letter marks (kit/pair_tags.gd: a tile at what it moves, the letter in the
##            pop-up at the control) already tie the two. The reason is recorded.
## A real link is chosen for a winch whenever the straight run to what it moves is
## short (LINK_MAX), clear of props and walkways, and never low across floor people
## walk: over water or a drop, along a wall, or over a pip's head (HEAD), so no rope
## hangs where a pip walks into it. kit/control_links.gd keeps it only when it
## crosses no other link, no other control already reaches the same crossing and
## the control has no other link. A control's own drawn model and the crossing's
## own drawn model are no obstacle to the run that plugs into them, near their own
## end; every other model is. Rods and loose ropes between stakes are gone: a rope
## always leaves a drum and ends on an eye.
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
## The longest straight run a real link is laid for (m): a few metres, so a link
## stays a small thing beside its control.
const LINK_MAX := 4.0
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
## A pip's head stands this high (m) over its floor (presentation/spirit_look.gd
## HEAD_CENTER.y 0.57 plus HEAD_HALF.y 0.28, and a little to spare): a rope over
## floor people walk runs higher than this, or not at all.
const HEAD := 0.9
## Where a rope ties on its eye, over the crossing's floor (kit/control_links.gd EYE_Y).
const EYE := 0.12

## Why no real link is laid (the vocabulary the guard reads).
const R_BLOCKED := "a prop or wall lies across the straight line"
const R_WALK := "the straight line crosses a bridge or stair people walk"
const R_FAR := "the run is longer than a link is laid"
const R_PLAIN := "the control has no drum or wheel for a rope"
const R_CROSS := "a link here would cross another link"
const R_SHARED := "another control's link already reaches this crossing"
const R_SPOT := "an item spot has no eye for a rope"
const R_DRY := "the rope would hang low over floor people walk"
const R_ONE := "the control already has its link"
const R_DOCK := "no clean end on the control's or the crossing's own model"
const REASONS := [R_BLOCKED, R_WALK, R_FAR, R_PLAIN, R_CROSS, R_SHARED, R_SPOT, R_DRY, R_ONE, R_DOCK]

## What lies along the straight line from `a` to `b` (floor-run points):
## {"clear", "wet" (water or an empty drop under part of it), "walk" (a crossing's deck under
## it), "low" (a rope leaving `hawse` m over `a` would hang under HEAD over a floor),
## "blocked" (a prop or wall), "length", "rise"}. `owner` is the control, whose own
## parts are no obstacle; `skip` the target crossing's rect (Rect2 or null), which
## the line may end in; `gate` the crossing, whose own drawn model the line may
## end in.
static func facts(router: LinkRoute, a: Vector3, b: Vector3, owner: String, skip: Variant, gate := "", hawse := 0.0) -> Dictionary:
	var found := {"detail": "", "clear": true, "wet": false, "walk": false, "low": false, "blocked": false, "length": a.distance_to(b), "rise": absf(b.y - a.y)}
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
		# The rope's height here over every floor under it: under a pip's head is a rope
		# across their walk.
		var rope_y := lerpf(a.y + hawse, b.y + EYE, t)
		var own_deck := skip is Rect2 and (skip as Rect2).grow(0.05).has_point(at)
		for floor: Dictionary in router.floors:
			if own_deck: break
			var over := rope_y - float(floor.y)
			if over < -0.05 or over >= HEAD: continue
			for piece: Rect2 in floor.pieces:
				if not piece.has_point(at): continue
				found.low = true
				if found.detail.is_empty(): found.detail = "low over %s at %s" % [floor.get("id", "floor"), at]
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
			# Marks and plaques crowd the ends. A drawn mesh (low and high) is solid, except
			# the control's own model near its end and the crossing's own model near its
			# end (the world's link_models), which the run plugs into within MARKS of them.
			if (ends.has(at_block) or crowded) and not block.has("low"): continue
			var model := str(block.get("model", ""))
			var models := model.split("|")
			if block.has("low") and crowded and not model.is_empty() and ((gate in models and span * (1.0 - t) < MARKS) or (owner in models and span * t < MARKS)): continue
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

## The link for a straight run with `facts`: {"style", "reason"}, the style
## GLOW (and a reason) when none fits. `spot`: the target is an item spot (a
## bucket, a raft or a lift's hook), not a crossing. `winch`: the control is
## drawn as a winch.
static func choose(f: Dictionary, spot: bool, winch: bool) -> Dictionary:
	if bool(f.blocked): return {"style": GLOW, "reason": R_BLOCKED}
	if bool(f.walk): return {"style": GLOW, "reason": R_WALK}
	if bool(f.get("low", false)) and winch and not spot: return {"style": GLOW, "reason": R_DRY}
	var length: float = f.length
	if length > LINK_MAX: return {"style": GLOW, "reason": R_FAR}
	if spot: return {"style": GLOW, "reason": R_SPOT}
	if not winch: return {"style": GLOW, "reason": R_PLAIN}
	return {"style": "crank", "reason": ""}

## How high a rope leaves control slot `slot` drawn in piece style `style`
## (0 when it is no winch).
static func winch_height(slot: String, style: String) -> float:
	return float(WINCH_STYLES.get(slot, {}).get(style, 0.0))

## Whether a way with `stats` (control_links.gd way_stats) is laid as a pipe: it
## runs a fair share of its length over water or a gap, or under a deck.
static func pipe_fits(stats: Dictionary) -> bool:
	return float(stats.wet) >= PIPE_WET_MIN
