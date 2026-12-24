extends RefCounted
## Where pips can get on a low gravity stage by jumping, and what they could skip that way.
##   closure()  at once and never too little: every top a jump could possibly reach (LowGravity.reach_cm between their
##              nearest edges, walls ignored). What it leaves out no pip ever reaches, so most checks end here.
##   reach()    over the real flights (core/physical/low_gravity.gd), minutes: from every place it reaches (a cell of `grid`
##              cm of a surface) a pip walks eight ways and jumps `jumps` ways under each steering habit; what it lands on
##              is searched in turn. Settles what the closure only suspects.
## `boost`: also off a friend's head, anywhere both could stand. The world is held as `sim` stands: shut crossings shut,
## lifts where they are.
const LowGravity = preload("res://core/physical/low_gravity.gd")
const WALKS := 8
## How a jump is steered, by thirds of its flight: 1 pushes on, 0 lets go, -1 pulls back.
const HABITS := [[1, 1, 1], [1, 0, 0], [0, 1, 1], [1, 1, -1], [0, 0, 1]]
const LONGEST := 260

## {surfaces: {id: cells reached}, cells, flights, ms}
static func reach(sim: RefCounted, slot: String, grid: int = 90, jumps: int = 8, habits: Array = HABITS.slice(0, 3), boost: bool = false) -> Dictionary:
	var started := Time.get_ticks_msec()
	var first: Dictionary = sim._players[slot].duplicate(true)
	# Where it gets to by itself, its friend out of its way.
	var bonks: bool = sim._bonks
	sim._bonks = false
	var seen: Dictionary = {_cell(first, grid): true}
	var waiting: Array = [first]
	var surfaces: Dictionary = {str(first.surface_id): 1}
	var flights := 0
	while not waiting.is_empty():
		var from: Dictionary = waiting.pop_back()
		var ends: Array = []
		for way in range(WALKS): ends.append(_play(sim, slot, from, _toward(way, WALKS), [1, 1, 1], false))
		for way in range(jumps):
			for habit: Array in habits:
				ends.append(_play(sim, slot, from, _toward(way, jumps), habit, true))
				if boost: ends.append(_play(sim, slot, _on_head(from), _toward(way, jumps), habit, true))
		flights += ends.size()
		for end: Dictionary in ends:
			if end.is_empty(): continue
			var cell := _cell(end, grid)
			if seen.has(cell): continue
			seen[cell] = true
			surfaces[str(end.surface_id)] = int(surfaces.get(str(end.surface_id), 0)) + 1
			waiting.append(end)
	sim._players[slot] = first
	sim._bonks = bonks
	sim.finished = false
	return {"surfaces": surfaces, "cells": seen.size(), "flights": flights, "ms": Time.get_ticks_msec() - started}

## `from` a friend's head there, as the jump starts.
static func _on_head(from: Dictionary) -> Dictionary:
	var up := int(from.height) + LowGravity.HEAD_CM
	return {"x": int(from.x), "z": int(from.z), "height": up, "surface_id": "", "air": [0, up, 0, 0, 0, 0, 0, 0]}

## Every top now: {id: {"top", "rect"} or {"top", "x", "z", "radius"}}. A shut crossing has none.
static func tops(sim: RefCounted) -> Dictionary:
	var found: Dictionary = {}
	var low: Dictionary = sim._low
	for floor: Dictionary in low.floors: found[floor.id] = floor
	for crossing: Dictionary in low.bridges + low.decks:
		if bool(sim._routes.get(crossing.id, false)): found[crossing.id] = crossing
	for box: Dictionary in low.boxes:
		if box.stands: found[LowGravity.ON + str(box.id)] = box
	for drum: Dictionary in low.drums: found[LowGravity.ON + str(drum.id)] = drum
	return found

## {id: true} for all a jump could possibly reach from `start` (surface ids).
static func closure(sim: RefCounted, start: Array, boost: bool = false) -> Dictionary:
	var all := tops(sim)
	var got: Dictionary = {}
	var waiting: Array = start.filter(func(id: String) -> bool: return all.has(id))
	for id: String in waiting: got[id] = true
	while not waiting.is_empty():
		var from: Dictionary = all[waiting.pop_back()]
		for id: String in all:
			if got.has(id): continue
			var up := int(all[id].top) - int(from.top) - (LowGravity.HEAD_CM if boost else 0)
			var far := LowGravity.reach_cm(sim._low, up)
			if far < 0 or gap(from, all[id]) > far: continue
			got[id] = true
			waiting.append(id)
	return got

## Between two tops' nearest edges, in cm.
static func gap(a: Dictionary, b: Dictionary) -> float:
	var one: Rect2 = _box(a)
	var two: Rect2 = _box(b)
	var apart := Vector2(maxf(0.0, maxf(two.position.x - one.end.x, one.position.x - two.end.x)), maxf(0.0, maxf(two.position.y - one.end.y, one.position.y - two.end.y)))
	return maxf(0.0, apart.length() - float(a.get("radius", 0)) - float(b.get("radius", 0)))

static func _box(top: Dictionary) -> Rect2:
	if top.has("rect"): return Rect2(float(top.rect[0]), float(top.rect[1]), float(top.rect[2]) - float(top.rect[0]), float(top.rect[3]) - float(top.rect[1]))
	return Rect2(float(top.x), float(top.z), 0.0, 0.0)

## What jumping skips on this stage as it starts, as messages: a shut crossing whose two floors one pip gets to anyway,
## alone or off its friend's head (unless all it reaches there beyond its own floor is in `boosts`, the level's word that it is meant), and a goal
## both pips get to alone with nothing opened, which leaves no puzzle. Where a level has `climbs`, only the way up between
## floors of two heights counts: falling down is free. `climbs`: floors empty hands are meant to jump up to; a goal on one must need an item
## (full hands never jump).
static func skips(sim: RefCounted, boosts: Array, climbs: Array = []) -> Array[String]:
	var found: Array[String] = []
	var goal := str(sim.stage.goal.surface_id)
	var climbed := goal in climbs
	if climbed and not '"item_id"' in JSON.stringify(sim.stage.get("goal_policy", {})): found.append("empty hands climb to the goal and it needs no item")
	var goes: Array = []
	var gated: Dictionary = {}
	for gate: Dictionary in sim.stage.get("gates", []): gated[str(gate.route_id)] = true
	# A goal that waits for an item is no finish without it, and full hands don't jump: quickest() is that check.
	var waits := "item_id" in JSON.stringify(sim.stage.get("goal_policy", {}).get("when", {}))
	for slot: String in ["p0", "p1"]:
		var start: Dictionary = sim._players[slot].duplicate(true)
		for boost: bool in [false, true]:
			var could := closure(sim, [str(start.surface_id)], boost)
			# Where each search sets off, and the shut crossings it could skip.
			var suspects: Dictionary = {}
			for bridge: Dictionary in sim.level.get("bridges", []):
				if bool(sim._routes.get(str(bridge.id), false)): continue
				# One no gate of this stage opens belongs to another stage: nothing here is skipped.
				if not gated.has(str(bridge.id)): continue
				var ends := [str(bridge.from_surface), str(bridge.to_surface)]
				if ends[0] == ends[1] or not (could.has(ends[0]) and could.has(ends[1])): continue
				# A boost floor is meant to be reached off a head: that excuses the way onto it, never one on from it.
				if boost and ends.all(func(end: String) -> bool: return end == str(start.surface_id) or end in boosts): continue
				# Which way up matters only where a level climbs.
				var tall: Array = [] if climbs.is_empty() else _floors(sim, ends)
				var from := ""
				if not tall.is_empty() and int(tall[0].top) != int(tall[1].top):
					if int(tall[0].top) > int(tall[1].top): ends.reverse()
					if ends[1] in climbs or not closure(sim, [ends[0]], boost).has(ends[1]): continue
					from = ends[0]
				if not suspects.has(from): suspects[from] = {}
				suspects[from][str(bridge.id)] = ends
			if not boost and not waits and not climbed and could.has(goal) and not suspects.has(""): suspects[""] = {}
			for from: String in suspects:
				# The closure ignores walls and running room: ask the real flights.
				if not from.is_empty(): sim._players[slot] = _middle(sim, from)
				var really := reach(sim, slot, 60, 12, HABITS.slice(0, 3), boost)
				sim._players[slot] = start.duplicate(true)
				print("    %s%s%s: %d places, %d flights in %d ms" % [slot, " off a head" if boost else " alone", " from " + from if from else "", really.cells, really.flights, really.ms])
				if not boost and not climbed and from.is_empty() and really.surfaces.has(goal): goes.append(slot)
				for id: String in suspects[from]:
					if suspects[from][id].all(func(end: String) -> bool: return really.surfaces.has(end)): found.append("%s%s gets to both ends of %s by jumping while it is shut" % [slot, ", off its friend's head," if boost else " alone", id])
	if goes.size() == 2 and not waits: found.append("both pips jump to the goal alone, with nothing opened")
	return found

static func _floors(sim: RefCounted, ids: Array) -> Array:
	return ids.map(func(id: String) -> Dictionary: return sim._low.floors.filter(func(floor: Dictionary) -> bool: return str(floor.id) == id)[0])

## A pip in the middle of floor `id`.
static func _middle(sim: RefCounted, id: String) -> Dictionary:
	var floor: Dictionary = _floors(sim, [id])[0]
	return {"x": (int(floor.rect[0]) + int(floor.rect[2])) / 2, "z": (int(floor.rect[1]) + int(floor.rect[3])) / 2, "height": int(floor.top), "surface_id": id}

static func _cell(player: Dictionary, grid: int) -> String:
	return "%s %d %d" % [player.surface_id, floori(int(player.x) / float(grid)), floori(int(player.z) / float(grid))]

static func _toward(way: int, ways: int) -> Vector2i:
	return Vector2i((Vector2.from_angle(TAU * way / ways) * 100.0).round())

## Where one move ends, {} for a fall.
static func _play(sim: RefCounted, slot: String, from: Dictionary, way: Vector2i, habit: Array, jump: bool) -> Dictionary:
	sim._players[slot] = from.duplicate(true)
	sim._events = []
	sim._drowned = {}
	var third := int(sim._low.ticks) / 3
	for tick in range(LONGEST):
		var push: int = habit[mini(tick / third, 2)]
		var frame := {"x": way.x * push, "z": way.y * push, "action": false}
		if jump and tick == 0: frame[LowGravity.PRESS] = true
		var was := LowGravity.places(sim)
		sim._low_was = was
		LowGravity.move(sim, frame, slot)
		LowGravity.settle(sim, slot, was)
		if not sim._drowned.is_empty():
			sim._drowned = {}
			return {}
		if sim._players[slot].has("air"): continue
		_took = tick + 1
		if jump or tick >= 7: break
	return sim._players[slot]

static var _took := 0

## The fewest ticks in which `slot`'s pip gets from where it stands to within `near` cm of `to`, on floor `floor_id`, over the
## real flights; -1 when that takes over `limit`. A thrown item in the air longer than this can be caught by its own thrower.
static func quickest(sim: RefCounted, slot: String, to: Vector2, floor_id: String, near: int, limit: int, grid: int = 40) -> int:
	var first: Dictionary = sim._players[slot].duplicate(true)
	var waiting: Dictionary = {0: [first]}
	var seen: Dictionary = {}
	var best := -1
	for ticks in range(limit + 1):
		for from: Dictionary in waiting.get(ticks, []):
			if best >= 0: break
			if str(from.surface_id) == floor_id and Vector2(from.x, from.z).distance_to(to) <= near:
				best = ticks
				break
			var cell := _cell(from, grid)
			if seen.has(cell): continue
			seen[cell] = true
			var straight := roundi(rad_to_deg((to - Vector2(from.x, from.z)).angle()))
			for turn: int in [0, 15, -15, 30, -30, 50, -50, 75, -75, 110, -110, 180]:
				var way := Vector2i((Vector2.from_angle(deg_to_rad(straight + turn)) * 100.0).round())
				for jump: bool in [false, true]:
					var end := _play(sim, slot, from, way, [1, 1, 1], jump)
					if end.is_empty(): continue
					var at := ticks + _took
					if at + int((Vector2(end.x, end.z).distance_to(to) - near) / 8.0) > limit: continue
					if not waiting.has(at): waiting[at] = []
					waiting[at].append(end)
		waiting.erase(ticks)
		if best >= 0: break
	sim._players[slot] = first
	sim.finished = false
	return best
