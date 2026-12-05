extends RefCounted
## World kit: which real link joins a control to what it moves, and when none
## does. A control belongs on or at the foot of what it moves (the level places it
## there), so a link is only ever a short, clean thing between the two models:
##   "crank": the control is already a winch (its lever "winch", selector
##            "rope_wheel", pad "crank" or "crank_board" look): its own drum or
##            wheel winds its line (a chain off a chain drum, a rope off a rope
##            one) straight to an iron eye fixed on the crossing it hauls;
##   "pipe":  a pipe along the way the router finds over the stage's surfaces
##            (under the water, down a wall, under a deck), ending in a collar on
##            its control and on what it moves; a bead runs along it while the
##            control is used;
##   "glow":  every other pair (the name the bakes keep). Nothing is drawn: the pair's
##            letter marks (kit/pair_tags.gd: a tile at what it moves, the letter in the
##            pop-up at the control) tie the two, and the sweep lists the pair as
##            needing its control placed closer (tests/control_links_sweep.gd).
## Every drawn line passes verdict(): at most LINK_MAX long from model to model,
## straight or one bend (no hairpin, no zigzag), never in the air (a pipe) and never
## on or low over floor people walk, but for FLOOR_STUB at each end where it meets
## its models. kit/control_links.gd keeps a line only when it crosses no other, no
## other control already reaches the same crossing and the control has no other
## link (its piece's own rope counts). A control's own drawn model and the
## crossing's own drawn model are no obstacle to the run that plugs into them,
## near their own end; every other model is.
## The looks (colours) are the "link" slot's styles (kit/control_links.gd
## LOOKS), so a theme restyles them; a new level needs no code of its own.
## Presentation only: nothing here feeds the simulation.

const LinkRoute = preload("res://presentation/kit/link_route.gd")
const LinkSockets = preload("res://presentation/kit/link_sockets.gd")
const WaterBodies = preload("res://presentation/kit/water_bodies.gd")

const PIPE := "pipe"
const STYLES := ["crank", PIPE]
const GLOW := "glow"
## The longest line drawn (m), from the control's model to the moved piece's,
## along the line. A control set on the frame or at the foot of what it moves
## stands within its own footprint (0.3 to 0.55 m) of it, and a line may still
## drop down a wall (a quay stands up to about a metre over the water): 1.5 m
## covers that, while a line longer than about a pip and a half (a pip stands
## 0.85 m) reads on a phone as a pipe laid across the level, not a part of the piece.
const LINK_MAX := 1.5
## A pair whose control stands further than this (m) from what it moves, past the
## control's footprint, gets no line and is not routed at all: no line of LINK_MAX
## spans it, whatever the two models reach out.
const REACH_SLACK := 0.5
## Where a line meets its models it may lie on their floor this far (m) from each
## end, along it: the foot of the control and of the crossing. Anywhere else, a
## line on or under a pip's head (HEAD) over a floor or a deck people walk is in the way.
const FLOOR_STUB := 0.5
## A pipe's legs into its sockets may cross the air this far (m) from each end;
## the rest of it lies on a surface: on the floor, under the water, down a wall,
## under a deck.
const AIR_END := 0.5
## The drawn line is checked every this far (m).
const SAMPLE := 0.04
## The piece styles that are a winch, by control slot (content/dressing/prop_styles.gd):
## the lever's winch, the selector's rope wheel, a pad's crank.
const WINCH_STYLES := {"lever": ["winch"], "selector": ["rope_wheel"], "pad": ["crank", "crank_board"]}
## A straight run is sampled this often (m), keeping this far (m) clear of each end.
const STEP := 0.1
const ENDS := 0.35
## A block within this height (m) of the run stands in its way.
const SAME_FLOOR := 0.35
## Within this far (m) of either end the marks and plaques that crowd a control and a
## crossing are no obstacle (a drawn mesh always is).
const MARKS := 0.9
## A drawn mesh whose top is this low (m) over the floor is flat ground, no obstacle.
const STANDS := 0.035
## A pip's head stands this high (m) over its floor (presentation/spirit_look.gd
## HEAD_CENTER.y 0.57 plus HEAD_HALF.y 0.28, and a little to spare): a line over
## floor people walk runs higher than this, or not at all.
const HEAD := 0.9

## Why no real link is laid (the vocabulary the guard reads).
const R_BLOCKED := "a prop or wall lies across the straight line"
const R_WALK := "the straight line crosses a bridge or stair people walk"
const R_FAR := "the line would be longer than a link is drawn"
const R_PLAIN := "the control has no drum or wheel for a rope"
const R_CROSS := "a link here would cross another link"
const R_SHARED := "another control's link already reaches this crossing"
const R_SPOT := "an item spot has no eye for a rope"
const R_DRY := "the line would lie on or hang low over floor people walk"
const R_ONE := "the control already has its link"
const R_DOCK := "no clean end on the control's or the crossing's own model"
const R_BENDS := "the line would bend more than once"
const R_AIR := "the pipe would hang in the air"
const REASONS := [R_BLOCKED, R_WALK, R_FAR, R_PLAIN, R_CROSS, R_SHARED, R_SPOT, R_DRY, R_ONE, R_DOCK, R_BENDS, R_AIR]
## What lies along the straight line from `a` to `b` (floor-run points):
## {"clear", "walk" (a crossing's deck under it), "blocked" (a prop or wall),
## "detail", "length"}. `owner` is the control, whose own parts are no obstacle;
## `skip` the target crossing's rect (Rect2 or null), which the line may end in;
## `gate` the crossing, whose own drawn model the line may end in.
static func facts(router: LinkRoute, a: Vector3, b: Vector3, owner: String, skip: Variant, gate := "") -> Dictionary:
	var found := {"detail": "", "clear": true, "walk": false, "blocked": false, "length": a.distance_to(b)}
	var flat := Vector2(b.x - a.x, b.z - a.z)
	var span := flat.length()
	var steps := maxi(1, int(ceil(span / STEP)))
	var low := minf(a.y, b.y)
	var high := maxf(a.y, b.y)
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
## drawn as a winch. How long and how clean the line drawn is, verdict() judges.
static func choose(f: Dictionary, spot: bool, winch: bool) -> Dictionary:
	if bool(f.blocked): return {"style": GLOW, "reason": R_BLOCKED}
	if bool(f.walk): return {"style": GLOW, "reason": R_WALK}
	if spot: return {"style": GLOW, "reason": R_SPOT}
	if not winch: return {"style": GLOW, "reason": R_PLAIN}
	return {"style": "crank", "reason": ""}

## Whether control slot `slot` drawn in piece style `style` is a winch.
static func is_winch(slot: String, style: String) -> bool:
	return (WINCH_STYLES.get(slot, []) as Array).has(style)

## Whether drawn `line` (a link's centre line, socket to socket: a pipe's, or a rope's
## or chain's as it hangs) is short and clean: {"reason" ("" when it is drawn, else
## why not), "detail", "length", "bends" (LinkSockets.bends)}. At most LINK_MAX long;
## at most one bend, no hairpin or zigzag; no point on or under a pip's head over
## floor or a deck people walk but within FLOOR_STUB of an end; a pipe (not `rope`)
## lies on a surface (verdict's _lies) but within AIR_END of an end. `surfaces`:
## {"floors" (the router's), "decks" (decks()), "water" (water_of(), may be empty)}.
static func verdict(line: PackedVector3Array, rope: bool, radius: float, surfaces: Dictionary) -> Dictionary:
	var length := 0.0
	for index in range(1, line.size()): length += line[index - 1].distance_to(line[index])
	var found := {"reason": "", "detail": "", "length": length, "bends": LinkSockets.bends(line)}
	if line.size() < 2: return _refused(found, R_DOCK, "no line")
	if length > LINK_MAX + 0.001: return _refused(found, R_FAR, "%.2f m, most %.2f m" % [length, LINK_MAX])
	var bends: Dictionary = found.bends
	if int(bends.count) > 1 or bool(bends.hairpin) or bool(bends.zigzag):
		return _refused(found, R_BENDS, "%d bends%s%s, the worst %.0f degrees at %s" % [int(bends.count), ", a hairpin" if bool(bends.hairpin) else "", ", a zigzag" if bool(bends.zigzag) else "", float(bends.turn), bends.at])
	var run := 0.0
	for index in range(1, line.size()):
		var seg := line[index - 1].distance_to(line[index])
		var count := maxi(1, int(ceilf(seg / SAMPLE)))
		for step in range(count + 1):
			var at := run + seg * float(step) / float(count)
			var p := line[index - 1].lerp(line[index], float(step) / float(count))
			var from_end := minf(at, length - at)
			if from_end <= minf(FLOOR_STUB, AIR_END): continue
			var lies := _lies(p, radius, surfaces)
			if from_end > FLOOR_STUB and not str(lies.walk).is_empty(): return _refused(found, R_DRY, "%s at %s, %.2f m along" % [lies.walk, p, at])
			if not rope and from_end > AIR_END and not bool(lies.held): return _refused(found, R_AIR, "at %s, %.2f m along" % [p, at])
		run += seg
	return found

static func _refused(found: Dictionary, reason: String, detail: String) -> Dictionary:
	found["reason"] = reason
	found["detail"] = detail
	return found

## How point `p` of a line of `radius` lies: {"walk": what walkable floor or deck it
## is on or low over ("" for none), "held": whether a pipe there lies on a surface
## (on a floor's top, in the water under its level, down a wall at a floor's edge
## or under a deck)}. A line down a wall at a floor's edge runs along that edge,
## out of the way, whatever floor lies below it.
static func _lies(p: Vector3, radius: float, surfaces: Dictionary) -> Dictionary:
	var flat := Vector2(p.x, p.z)
	var found := {"walk": "", "held": false}
	var water: Callable = surfaces.get("water", Callable())
	if water.is_valid():
		var sea: Dictionary = water.call(flat)
		if not sea.is_empty() and p.y < float(sea.low): found.held = true
	for deck: Dictionary in surfaces.get("decks", []):
		if not (deck.rect as Rect2).has_point(flat): continue
		if p.y < float(deck.low) - 0.05:
			found.held = true
			continue
		if p.y < float(deck.y) + HEAD and str(found.walk).is_empty(): found.walk = "a deck"
	var edge := LinkRoute.COLUMN + radius + 0.08
	var walled := false
	for floor: Dictionary in surfaces.get("floors", []):
		var y := float(floor.y)
		var inside := false
		var off := INF
		for piece: Rect2 in floor.pieces:
			if piece.has_point(flat): inside = true
			off = minf(off, _off(piece, flat))
		if inside:
			var over := p.y - y
			if over >= -0.05 and over <= LinkRoute.ROOF + radius + 0.03: found.held = true
			if over >= -0.05 and over < HEAD and str(found.walk).is_empty(): found.walk = "floor %s" % floor.get("id", "")
		elif p.y <= y + 0.15 and off <= edge: walled = true
	if walled:
		found.held = true
		found.walk = ""
	return found

## How far `at` lies outside `rect` (0 inside).
static func _off(rect: Rect2, at: Vector2) -> float:
	var nearest := Vector2(clampf(at.x, rect.position.x, rect.end.x), clampf(at.y, rect.position.y, rect.end.y))
	return nearest.distance_to(at)

## The stage's decks, bridges and stairs people walk ({rect, y (its top), low}),
## from its plan: what a line keeps off (verdict) and what the router keeps out of.
static func decks(view: Dictionary) -> Array:
	var found: Array = []
	for route: Dictionary in view.get("bridges", []):
		var top := float(route.get("height_cm", route.get("from_height_cm", 0))) / 100.0
		found.append({"rect": rect_m(route.rect_cm), "y": top, "low": top})
	for stair: Dictionary in view.get("stairs", []):
		var from := float(stair.get("from_height_cm", 0)) / 100.0
		var to := float(stair.get("to_height_cm", from * 100.0)) / 100.0
		found.append({"rect": rect_m(stair.rect_cm).grow(0.1), "y": maxf(from, to), "low": minf(from, to)})
	return found

## The water under a point (x, z, m) of the world's `waters` (kit/water_bodies.gd's
## holder): {low (its lowest level), bed} or {}; an empty Callable for a stage with none.
static func water_of(waters: Variant) -> Callable:
	if waters == null or (waters.water as Dictionary).is_empty(): return Callable()
	var levels: Dictionary = waters.water_levels()
	return func(at: Vector2) -> Dictionary:
		var body := WaterBodies.body_in(waters.water, at * 100.0)
		if body.is_empty(): return {}
		var low := INF
		for level: float in (levels.get(body, waters.levels_of(body)) as Dictionary).values(): low = minf(low, level)
		return {"low": low, "bed": WaterBodies.bed_in(waters.water, at * 100.0)}

## A plan rectangle [x0, z0, x1, z1] (cm) in metres.
static func rect_m(r: Array) -> Rect2:
	return Rect2(Vector2(float(r[0]), float(r[1])) / 100.0, Vector2(float(r[2] - r[0]), float(r[3] - r[1])) / 100.0)
