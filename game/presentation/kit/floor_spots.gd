extends RefCounted
## World kit: finding a clear spot on a stage's floor for something small and
## flat, shared by the pair tags (kit/pair_tags.gd) and the ownership marks
## (kit/owner_mark.gd), so both keep clear of each other and of the stage the
## same way.
##
## find() tries a spot's preferred places in order (its ends), and around
## each the nearest offsets first, rings of STEP outward; it takes the first
## spot that lies wholly on a floor of its own (islands at its height, a
## crossing only when asked and only the one under its place, or the floors
## its surfaces name) and keeps `gap` from every thing to avoid and every
## spot already taken. With no clear spot it returns the one that clashes
## least, with what it runs into, so callers and tests can name the clash.
##
## Things to avoid and taken spots are plain data: {rect} or {centre, radius},
## an optional y (only things within 0.3 m of a spot's floor count) or above
## (a walkable top: only spots lower than it count, tops()) and `what` (named
## in a clash). Presentation only: nothing here feeds the simulation.

const Surfaces = preload("res://presentation/kit/surfaces.gd")
const StaticBatch = preload("res://presentation/kit/static_batch.gd")
## A floor's edge trims and strips run this far in from its rectangle (its "inset" where it says).
const FLOOR_INSET := 0.045
## A flat tile lies this far over its floor: over everything the floor draws on
## its walking surface (Surfaces.RELIEF_TOP) by more than the depth buffer tells
## apart, and under a spirit's ground shadow (24 mm).
const LIFT := Surfaces.RELIEF_TOP + 0.004
## A mesh whose top is within this of a tile's counts as lying under it.
const SPAN_TOLERANCE := 0.003
## The squares (m) by_square() sorts things into.
const SQUARE := 1.0
## A drawn mesh whose box is wider than this is read by its triangles, in cells this wide.
const BIG_BOX := 1.0
const CELL := 0.1
## Things this much higher or lower than a spot's floor never meet it.
const SAME_FLOOR := 0.3

## Every floor of `view`: islands, and crossings (marked "crossing"), at their heights.
static func floors_of(view: Dictionary) -> Array:
	var found: Array = []
	for island: Dictionary in view.get("islands", []): found.append({"rect": rect_of(island.rect_cm), "y": float(island.get("height_cm", 0)) / 100.0, "id": str(island.id), "crossing": false})
	for route: Dictionary in view.get("bridges", []): found.append({"rect": rect_of(route.rect_cm), "y": float(route.get("height_cm", route.get("from_height_cm", 0))) / 100.0, "id": str(route.id), "crossing": true})
	return found

## Where a floor or crossing of `view` lies over a lower one, as things a
## spot under it keeps clear of: {rect (the overlap), above (the top's highest
## height, either end of a deck that lowers or rises), what}. A flat thing
## under a walkable top is hidden where a pip walks over it; clash() counts
## one only over a spot lower than it. A stage with no floor over another
## adds nothing to check.
static func tops(view: Dictionary) -> Array:
	var all: Array = []
	for list: String in ["islands", "bridges"]:
		for space: Dictionary in view.get(list, []):
			var heights: Array = ["height_cm", "from_height_cm", "to_height_cm"].filter(func(key: String) -> bool: return space.has(key)).map(func(key: String) -> float: return float(space[key]) / 100.0)
			if heights.is_empty(): heights = [0.0]
			all.append({"rect": rect_of(space.rect_cm), "above": heights.max(), "low": heights.min(), "what": "%s %s over it" % ["floor" if list == "islands" else "crossing", space.get("id", "")]})
	var found: Array = []
	for top: Dictionary in all:
		for under: Dictionary in all:
			if float(under.low) < float(top.above) - 0.06 and (under.rect as Rect2).intersects(top.rect): found.append({"rect": (under.rect as Rect2).intersection(top.rect), "above": top.above, "what": top.what})
	return found

## Every solid thing the world drew on a floor, as things a flat tile keeps
## clear of: {rect, low, high (its height span, terrain space), what}. A tile
## lies LIFT over a floor, so a mesh that spans that height over its footprint
## (a raised cap, a grass tuft, a winch base, a gate's sill) would hide it;
## clash() counts one only when its span reaches the spot's own LIFT. Meshes
## lying under a tile (the floor's own planks and trims) or over it (an
## overhead deck, which tops() covers) never do; what stands or hangs up to HIDE_HIGH over a floor comes too ("over"), for hidden(). Spirits and their shadows
## move over tiles by design and the kit's own tiles are not scenery. Taken
## once the world has built its scenery, from its terrain.
static func drawn(world: Object, floors: Array, near: Array) -> Array:
	var terrain: Variant = world.get("terrain")
	if not terrain is Node3D or near.is_empty(): return []
	var heights: Array = []
	for f: Dictionary in floors:
		if float(f.y) not in heights: heights.append(float(f.y))
	var to_terrain: Transform3D = (terrain as Node3D).global_transform.affine_inverse()
	var found: Array = []
	var known: Dictionary = {}
	for node: MeshInstance3D in (terrain as Node3D).find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = node.mesh
		if mesh == null: continue
		var at: Transform3D = to_terrain * node.global_transform
		# Each piece the node draws that is near a place and reaches the height of
		# a tile on one of the stage's floors: [box, its mesh, its transform]. A
		# folded batch gives its leaves' own meshes, so a world reads the same
		# folded or not.
		var pieces: Array = []
		if node.has_meta(StaticBatch.PARTS_META):
			for part: Array in node.get_meta(StaticBatch.PARTS_META):
				var place: Transform3D = at * (part[0] as Transform3D)
				var box: AABB = place * (part[1] as AABB)
				if _shows(box.position.y, box.end.y, heights) and _near(Rect2(box.position.x, box.position.z, box.size.x, box.size.z), near): pieces.append([box, part[3] if part.size() > 3 else mesh, place if part.size() > 3 else at, part[1], place])
		else:
			var box: AABB = at * node.get_aabb()
			if _shows(box.position.y, box.end.y, heights) and _near(Rect2(box.position.x, box.position.z, box.size.x, box.size.z), near): pieces.append([box, mesh, at, node.get_aabb(), at])
		if pieces.is_empty() or not node.is_visible_in_tree() or _soft(node, terrain, known): continue
		var what := "the world's " + str(node.name)
		for piece: Array in pieces:
			var box: AABB = piece[0]
			# A big mesh's box says little (a rail round a gallery covers all of
			# it): its own triangles tell where it stands.
			var reaches := _reaches(box.position.y, box.end.y, heights)
			if box.size.x > BIG_BOX or box.size.z > BIG_BOX:
				if reaches: found.append_array(_cells(piece[1], piece[2], heights, near, what))
				elif _beam(box.size): found.append({"rect": Rect2(box.position.x, box.position.z, box.size.x, box.size.z), "low": box.position.y, "high": box.end.y, "what": what, "over": true})
				continue
			if reaches: found.append({"rect": Rect2(box.position.x, box.position.z, box.size.x, box.size.z), "low": box.position.y, "high": box.end.y, "what": what})
			else:
				for part: AABB in _slim(box, piece[3], piece[4]): found.append({"rect": Rect2(part.position.x, part.position.z, part.size.x, part.size.z), "low": part.position.y, "high": part.end.y, "what": what, "over": true})
	return found

## How high (m) a thing's view over the floor behind it is counted, in slices of HIDE_SLICE, from HIDE_LOW up.
const HIDE_LOW := 0.12
const HIDE_HIGH := 2.7
const HIDE_SLICE := 0.4
const SLIM_CUTS := 4

## What `box`, a mesh's box `local` placed by `at`, hides from: a thin plate turned slantwise (a mirror's glass) fills little of the
## box round it, so it is that box cut across its length where the cuts together cover less than half of it.
static func _slim(box: AABB, local: AABB, at: Transform3D) -> Array[AABB]:
	var along := 0
	var spans: Array = range(3).map(func(axis: int) -> float: return flat(at.basis[axis] * local.size[axis]).length())
	for axis: int in range(3):
		if spans[axis] > spans[along]: along = axis
	var cuts: Array[AABB] = []
	var covers := 0.0
	for index: int in range(SLIM_CUTS):
		var part := local
		part.size[along] /= float(SLIM_CUTS)
		part.position[along] += part.size[along] * float(index)
		cuts.append(at * part)
		covers += cuts[-1].size.x * cuts[-1].size.z
	return cuts if covers < box.size.x * box.size.z * 0.5 else [box] as Array[AABB]

## Whether a long mesh this `size` is a beam or a shaft lying straight: its box is what it hides from over a floor.
static func _beam(size: Vector3) -> bool:
	return minf(size.x, size.z) > 0.08 and maxf(minf(size.x, size.z), size.y) < 0.4

## Whether a span from `low` to `high` lies in the first HIDE_HIGH over a floor at any of `heights`.
static func _shows(low: float, high: float, heights: Array) -> bool:
	for y: float in heights:
		if low < y + HIDE_HIGH and high > y: return true
	return false

## The floor that what stands or hangs over it (`things`, as drawn()) hides from a camera standing `from` what it looks at, as things
## with a "y": for find()'s "hidden", which a spot goes round where it can. A big mesh (a "cell" of one) is a rail or a rock
## face more than a post, and counts for none.
static func hidden(things: Array, floors: Array, from: Vector3) -> Array:
	var over := -Vector2(from.x, from.z) / from.y
	var heights: Array = []
	for f: Dictionary in floors:
		if float(f.y) not in heights: heights.append(float(f.y))
	var found: Array = []
	for thing: Dictionary in things:
		if not thing.has("high") or thing.has("cell"): continue
		for y: float in heights:
			var tall := minf(float(thing.high) - y, HIDE_HIGH)
			var at := maxf(float(thing.low) - y, 0.0)
			while tall > HIDE_LOW and at < tall - 0.001:
				var to := minf(at + HIDE_SLICE, tall)
				var rect: Rect2 = thing.rect
				found.append({"rect": Rect2(rect.position + over * at, rect.size).merge(Rect2(rect.position + over * to, rect.size)), "y": y})
				at = to
	return found

## Whether a span from `low` to `high` reaches a tile on a floor at any of `heights`.
static func _reaches(low: float, high: float, heights: Array) -> bool:
	for y: float in heights:
		if spans(low, high, y): return true
	return false

## `regions` with every pair that touches made one (their union), so a long
## list of overlapping places is a short list of areas.
static func merged(regions: Array) -> Array:
	var found: Array = regions.duplicate()
	var again := true
	while again:
		again = false
		for index in range(found.size()):
			for other in range(index + 1, found.size()):
				if (found[index] as Rect2).intersects(found[other]):
					found[index] = (found[index] as Rect2).merge(found[other])
					found.remove_at(other)
					again = true
					break
			if again: break
	return found

## Whether `rect` meets any of the regions `near`.
static func _near(rect: Rect2, near: Array) -> bool:
	for region: Rect2 in near:
		if region.intersects(rect): return true
	return false

## The grid cells (CELL across) a big mesh's triangles reach at the tile
## heights of `heights`, inside the regions `near`, as drawn() things, each
## with the span of the triangles over it.
static func _cells(mesh: Mesh, at: Transform3D, heights: Array, near: Array, what: String) -> Array:
	var points := at * mesh.get_faces()
	# Most triangles lie far from every region or off every tile height: a cheap
	# box test against all regions and all heights drops them before the exact ones.
	var area: Rect2 = near[0]
	for region: Rect2 in near: area = area.merge(region)
	var lowest := INF
	var highest := -INF
	for y: float in heights:
		lowest = minf(lowest, y + LIFT - SPAN_TOLERANCE)
		highest = maxf(highest, y + LIFT)
	var cells: Dictionary = {}
	for index in range(0, points.size() - 2, 3):
		var a := points[index]
		var b := points[index + 1]
		var c := points[index + 2]
		var from := a.min(b).min(c)
		var to := a.max(b).max(c)
		if from.y > highest or to.y <= lowest or from.x > area.end.x or to.x < area.position.x or from.z > area.end.y or to.z < area.position.y: continue
		if not _reaches(from.y, to.y, heights): continue
		var span := Rect2(from.x, from.z, to.x - from.x, to.z - from.z)
		for region: Rect2 in near:
			if not region.intersects(span): continue
			var clip := region.intersection(span)
			for x in range(int(floorf(clip.position.x / CELL)), int(floorf(clip.end.x / CELL)) + 1):
				for z in range(int(floorf(clip.position.y / CELL)), int(floorf(clip.end.y / CELL)) + 1):
					var key := Vector2i(x, z)
					# (lowest, highest) of the triangles over the cell.
					var seen: Vector2 = cells.get(key, Vector2(INF, -INF))
					cells[key] = Vector2(minf(seen.x, from.y), maxf(seen.y, to.y))
	# Neighbouring cells of one span down a column are one thing, so a long rail is a few.
	var keys: Array = cells.keys()
	keys.sort()
	var found: Array = []
	var run: Dictionary = {}
	var last := Vector2i.ZERO
	for key: Vector2i in keys:
		var cell: Vector2 = cells[key]
		if not run.is_empty() and key.x == last.x and key.y == last.y + 1 and cell.x == run.low and cell.y == run.high:
			var longer: Rect2 = run.rect
			longer.size.y += CELL
			run.rect = longer
		else:
			if not run.is_empty(): found.append(run)
			run = {"rect": Rect2(Vector2(key) * CELL, Vector2(CELL, CELL)), "low": cell.x, "high": cell.y, "what": what, "cell": true}
		last = key
	if not run.is_empty(): found.append(run)
	return found

## Whether something from height `low` to `high` reaches the height of a tile
## lying on a floor at `y`.
static func spans(low: float, high: float, y: float) -> bool:
	return low <= y + LIFT and high > y + LIFT - SPAN_TOLERANCE

## Whether `node` is a pair tag, a spirit (it has a Facing child) or a shadow.
static func _soft(node: Node, terrain: Node, known: Dictionary) -> bool:
	if node == terrain or node == null: return false
	var id := node.get_instance_id()
	if not known.has(id):
		var name := str(node.name)
		known[id] = name.begins_with("PairTag") or name.contains("Shadow") or name.contains("Shade") or node.has_node("Facing") or _soft(node.get_parent(), terrain, known)
	return known[id]

## The stage's own fixed things a spot keeps clear of: stairs (and their
## steps), obstacles and drops, with heights where the stage gives them.
static func stage_things(view: Dictionary) -> Array:
	var found: Array = []
	var heights: Dictionary = {}
	for island: Dictionary in view.get("islands", []): heights[str(island.id)] = float(island.get("height_cm", 0)) / 100.0
	for stair: Dictionary in view.get("stairs", []): found.append({"rect": rect_of(stair.rect_cm), "what": "stair " + str(stair.id)})
	for key: String in ["obstacles", "drops"]:
		for thing: Dictionary in view.get(key, []):
			var entry := {"rect": rect_of(thing.rect_cm), "what": "%s %s" % [key.trim_suffix("s"), thing.get("id", "")]}
			if heights.has(str(thing.get("surface_id", ""))): entry["y"] = heights[str(thing.surface_id)]
			found.append(entry)
	return found

## Radius of a handoff's ring, where the two spirits meet.
const HANDOFF_RADIUS := 0.6

## Everything on a stage a small flat thing keeps clear of: its stage_things,
## each control's disc (a pad its own radius, a light receiver 0.3 m, any
## other control 0.2 m), the goal's disc, the handoff ring `handoff_reach`
## past its radius, the world's own scenery (_pair_keep_clear) and, with
## `covers`, the dressing's rugs and paths (floor_covers), which a gate's post
## may stand on but a flat tile never lies on. Each disc names what it belongs
## to as "owner", so a marker of that thing may come closer to it.
static func scenery(view: Dictionary, world: Object, handoff_reach: float, covers: bool = true) -> Array:
	var found := stage_things(view)
	var pads: Array = view.get("pressure_pads", []) + view.get("ball_pads", [])
	var receivers: Array = view.get("optics", {}).get("receivers", view.get("optical_field", {}).get("receivers", []))
	var entities: Dictionary = {}
	for entity: Dictionary in pads + view.get("levers", []) + view.get("controls", []) + receivers:
		if entity.has("id") and entity.has("position_cm"): entities[str(entity.id)] = entity
	var ids_of := func(list: Array) -> Array: return list.map(func(entity: Dictionary) -> String: return str(entity.get("id", "")))
	var levers: Array = ids_of.call(view.get("levers", []))
	var pad_ids: Array = ids_of.call(pads)
	var receiver_ids: Array = ids_of.call(receivers)
	for id: String in entities:
		var entity: Dictionary = entities[id]
		var at: Vector3 = world.call(&"_pair_control_anchor", entity)
		var radius := 0.2
		if id in levers: radius = 0.2
		elif id in pad_ids: radius = float(entity.get("radius_cm", 20)) / 100.0
		elif id in receiver_ids: radius = 0.3
		found.append({"centre": flat(at), "radius": radius, "y": at.y, "what": "control " + id, "owner": id})
	var goal: Dictionary = view.get("goal", {})
	if goal.has("position_cm"): found.append({"centre": Vector2(float(goal.position_cm[0]), float(goal.position_cm[1])) / 100.0, "radius": float(goal.get("radius_cm", 40)) / 100.0, "what": "the goal", "owner": str(goal.get("id", "goal"))})
	var handoff: Variant = view.get("handoff")
	if handoff is Dictionary and handoff.has("position_cm"): found.append({"centre": Vector2(float(handoff.position_cm[0]), float(handoff.position_cm[1])) / 100.0, "radius": HANDOFF_RADIUS + handoff_reach, "what": "the handoff", "owner": "handoff"})
	found.append_array(world.call(&"_pair_keep_clear"))
	if covers: found.append_array(world.call(&"floor_covers"))
	return found

## The nearest clear spot `size` across (x and z) to the first of
## `spec.ends` that has one. spec: {size: Vector2, ends: Array of Vector3,
## surfaces: Array of floor ids also allowed, on_crossing: bool (the crossing
## under a place may hold it), gap, step, rings, fine (sixteen directions, not eight), hidden (floor out of the camera's
## sight, hidden(): a spot steps up to HIDDEN_COST further to be seen), best (a spot already found, to beat), by ({at, reach}:
## what the spot belongs to, which one of its tiles must lie within reach of)}. Returns {at (floor point of
## its centre), rect, clash (Array of what it runs into; empty when clear), cost (how far it stepped and what it could not avoid), hidden (_covered())}.
const HIDDEN_COST := 1.5
## A spot this share of one tile hidden is as good as all hidden: its letter is cut through.
const HIDDEN_FULL := 0.25
const HIDDEN_POINTS := 6

static func find(spec: Dictionary, floors: Array, things: Array, taken: Array) -> Dictionary:
	var size: Vector2 = spec.size
	var gap := float(spec.get("gap", 0.05))
	var step := float(spec.get("step", 0.12))
	var rings := int(spec.get("rings", 10))
	var surfaces: Array = spec.get("surfaces", [])
	var best: Dictionary = spec.get("best", {"cost": INF})
	var ends: Array = spec.ends
	for end in range(ends.size()):
		var at: Vector3 = ends[end]
		# Only what lies within reach of this place can meet a spot found from it.
		var reach := maxf(size.x, size.y) + step * float(rings) + 0.6
		var close: Array = []
		var here := flat(at)
		for thing: Dictionary in things:
			if thing.has("rect"):
				var r: Rect2 = thing.rect
				if here.x < r.position.x - reach or here.x > r.end.x + reach or here.y < r.position.y - reach or here.y > r.end.y + reach: continue
			elif not near(thing, here, reach): continue
			if thing.has("above") and float(thing.above) < at.y + 0.06 - SAME_FLOOR: continue
			close.append(thing)
		var close_taken := taken.filter(func(thing: Dictionary) -> bool: return near(thing, flat(at), reach))
		# Islands at its height, and a crossing only when asked and its place is
		# on it: a spot never lies on a crossing that may not be there.
		var home := floors.filter(func(f: Dictionary) -> bool: return absf(float(f.y) - at.y) < 0.06 and (f.rect as Rect2).grow(reach).has_point(flat(at)) and (not f.crossing or (bool(spec.get("on_crossing", false)) and (f.rect as Rect2).grow(0.05).has_point(flat(at)))))
		for id: String in surfaces:
			for f: Dictionary in floors:
				if f.id == id and not f.crossing and f not in home: home.append(f)
		var close_all := close + close_taken
		# What a spot at each height can stand on and can meet at all.
		var level: Dictionary = {}
		var behind: Array = (spec.get("hidden", []) as Array).filter(func(thing: Dictionary) -> bool: return near(thing, here, reach))
		for offset: Vector2 in offsets(step, rings, bool(spec.get("fine", false))):
			# A spot this far costs more than the best one even with nothing in its way.
			if offset.length() + float(end) * 10.0 >= float(best.cost): continue
			var centre := flat(at) + offset
			var rect := Rect2(centre - size * 0.5, size)
			var y := at.y
			for f: Dictionary in home:
				if (f.rect as Rect2).has_point(centre): y = float(f.y)
			if not level.has(y): level[y] = [home.filter(func(f: Dictionary) -> bool: return absf(float(f.y) - y) < 0.06), close_all.filter(func(thing: Dictionary) -> bool: return _at_height(thing, y)), behind.filter(func(thing: Dictionary) -> bool: return absf(float(thing.y) - y) < 0.06).map(func(thing: Dictionary) -> Rect2: return thing.rect)]
			var astray := spec.has("by") and _astray(rect, spec.by)
			if astray and offset.length() + float(end) * 10.0 + 100.0 >= float(best.cost): continue
			var found := clash(rect, y, level[y][0], level[y][1], gap, ceili(float(best.cost) / 100.0) if is_finite(float(best.cost)) else 1 << 30)
			if astray: found.append("%.1f m from what it belongs to" % float(spec.by.reach))
			var cost := float(found.size()) * 100.0 + offset.length() + float(end) * 10.0
			var unseen := _covered(rect, level[y][2]) if cost < float(best.cost) and not behind.is_empty() else 0.0
			cost += HIDDEN_COST * unseen
			if cost < float(best.cost): best = {"cost": cost, "at": Vector3(centre.x, y, centre.y), "rect": rect, "clash": found, "hidden": unseen}
			if found.is_empty() and behind.is_empty(): break
		if (best.clash as Array).is_empty(): break
	return {"at": best.at, "rect": best.rect, "clash": best.clash, "cost": best.cost, "hidden": best.hidden}

## Whether every tile of a spot `rect` (a row of squares) lies further from `by` than its reach, centre to centre.
static func _astray(rect: Rect2, by: Dictionary) -> bool:
	var middles := rect.grow(-minf(rect.size.x, rect.size.y) * 0.5)
	return (by.at as Vector2).distance_to((by.at as Vector2).clamp(middles.position, middles.end)) > float(by.reach)

## How much of a spot `rect` the rects of hidden() at its height, `behind`, cover: up to 1 at HIDDEN_FULL of a tile, then a little more for each
## further share of one, so the least hidden of several hidden spots wins. Parts of one thing hide the same floor, so it is counted
## in points of the spot, HIDDEN_POINTS along a tile.
static func _covered(rect: Rect2, behind: Array) -> float:
	var over: Array[Rect2] = []
	for hidden_rect: Rect2 in behind:
		if rect.intersects(hidden_rect): over.append(hidden_rect)
	if over.is_empty(): return 0.0
	var step := minf(rect.size.x, rect.size.y) / float(HIDDEN_POINTS)
	var covered := 0
	for x: int in range(roundi(rect.size.x / step)):
		for z: int in range(roundi(rect.size.y / step)):
			var point := rect.position + Vector2(float(x) + 0.5, float(z) + 0.5) * step
			for hidden_rect: Rect2 in over:
				if not hidden_rect.has_point(point): continue
				covered += 1
				break
	var share := float(covered) / float(HIDDEN_POINTS * HIDDEN_POINTS)
	return minf(1.0, share / HIDDEN_FULL) + share

## `things` by the SQUARE squares of the floor they lie over, so a search for many spots looks only at what is by each
## (nearby): {"things", "cells": square -> indices}.
static func by_square(things: Array) -> Dictionary:
	var cells: Dictionary = {}
	for index: int in range(things.size()):
		var thing: Dictionary = things[index]
		var box: Rect2 = thing.rect if thing.has("rect") else Rect2((thing.centre as Vector2) - Vector2.ONE * float(thing.radius), Vector2.ONE * float(thing.radius) * 2.0)
		for x: int in range(floori(box.position.x / SQUARE), floori(box.end.x / SQUARE) + 1):
			for z: int in range(floori(box.position.y / SQUARE), floori(box.end.y / SQUARE) + 1):
				var square := Vector2i(x, z)
				if not cells.has(square): cells[square] = []
				cells[square].append(index)
	return {"things": things, "cells": cells}

## The things of by_square() that lie over any square `rects` touch, in their own order.
static func nearby(squares: Dictionary, rects: Array) -> Array:
	var seen: Dictionary = {}
	for box: Rect2 in rects:
		for x: int in range(floori(box.position.x / SQUARE), floori(box.end.x / SQUARE) + 1):
			for z: int in range(floori(box.position.y / SQUARE), floori(box.end.y / SQUARE) + 1):
				for index: int in squares.cells.get(Vector2i(x, z), []): seen[index] = true
	var order := seen.keys()
	order.sort()
	return order.map(func(index: int) -> Dictionary: return squares.things[index])

## What `rect` at height `y` runs into: its floor's edge, a thing to avoid,
## a spot already taken. It stops looking at `limit` of them.
static func clash(rect: Rect2, y: float, home: Array, things: Array, gap: float, limit: int = 1 << 30) -> Array:
	var found: Array = []
	var inside := not home.is_empty()
	for corner: Vector2 in [rect.position, rect.position + Vector2(rect.size.x, 0), rect.end, rect.position + Vector2(0, rect.size.y)]:
		var on := false
		for f: Dictionary in home:
			if (f.rect as Rect2).grow(-float(f.get("inset", FLOOR_INSET))).has_point(corner): on = true
		if not on: inside = false
	if not inside: found.append("off its floor" if not home.is_empty() else "off its floor (no floor at %.2f m here)" % y)
	var wide := rect.grow(gap)
	for thing: Dictionary in things:
		if found.size() >= limit: break
		# Most things lie far from a spot: a thing that misses the widened spot never clashes.
		if thing.has("rect") and not wide.intersects(thing.rect): continue
		if not _at_height(thing, y): continue
		if hits(rect if thing.has("above") or thing.has("high") else wide, thing): found.append(str(thing.what))
	return found

## Whether `thing` is in the way of a spot at height `y` at all. A drawn mesh hides a tile only where it spans the tile's
## own height.
static func _at_height(thing: Dictionary, y: float) -> bool:
	if thing.has("y") and absf(float(thing.y) - y) > SAME_FLOOR: return false
	if thing.has("above") and float(thing.above) < y + 0.06: return false
	return not thing.has("high") or spans(float(thing.low), float(thing.high), y)

## Whether `rect` meets `thing` ({rect} or {centre, radius}).
static func hits(rect: Rect2, thing: Dictionary) -> bool:
	if thing.has("rect"): return rect.intersects(thing.rect)
	var centre: Vector2 = thing.centre
	var nearest := Vector2(clampf(centre.x, rect.position.x, rect.end.x), clampf(centre.y, rect.position.y, rect.end.y))
	return nearest.distance_to(centre) < float(thing.radius)

## Whether `thing` lies within `reach` of `at`.
static func near(thing: Dictionary, at: Vector2, reach: float) -> bool:
	if thing.has("rect"): return (thing.rect as Rect2).grow(reach).has_point(at)
	return (thing.centre as Vector2).distance_to(at) <= reach + float(thing.radius)

## Its place, then rings of `step` in eight directions, nearest first.
## With `fine`, eight more directions between those, a ring's own distance
## out, and every offset in order of its true distance. Each kind is made once.
static var _offsets: Dictionary = {}
static func offsets(step: float, rings: int, fine: bool = false) -> Array[Vector2]:
	var kind := [step, rings, fine]
	if not _offsets.has(kind): _offsets[kind] = _offsets_of(step, rings, fine)
	return _offsets[kind]

static func _offsets_of(step: float, rings: int, fine: bool) -> Array[Vector2]:
	var found: Array[Vector2] = [Vector2.ZERO]
	for ring in range(1, rings + 1):
		for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN, Vector2(1, -1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			found.append(direction * step * float(ring))
		if fine:
			for direction: Vector2 in [Vector2(2, 1), Vector2(-2, 1), Vector2(2, -1), Vector2(-2, -1), Vector2(1, 2), Vector2(-1, 2), Vector2(1, -2), Vector2(-1, -2)]:
				found.append(direction.normalized() * step * float(ring))
	if not fine: return found
	# Truly nearest first (a diagonal lies farther out than its ring), ties in list order.
	var order := range(found.size())
	order.sort_custom(func(a: int, b: int) -> bool: return found[a].length() < found[b].length() - 0.000001 or (absf(found[a].length() - found[b].length()) <= 0.000001 and a < b))
	var sorted: Array[Vector2] = []
	for index: int in order: sorted.append(found[index])
	return sorted

static func flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)

static func rect_of(r: Array) -> Rect2:
	return Rect2(Vector2(float(r[0]), float(r[1])) / 100.0, Vector2(float(r[2] - r[0]), float(r[3] - r[1])) / 100.0)
