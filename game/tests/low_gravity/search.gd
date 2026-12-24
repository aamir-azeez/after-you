extends RefCounted
## Looks for a way round a low gravity stage: everywhere one pip can get to by itself, over the real flights
## (core/physical/low_gravity.gd), with the other pip standing still. From every place it reaches (a cell of `grid` cm
## of a surface) it walks eight ways and jumps `jumps` ways under each steering habit; what it lands on is searched in turn.
## The world is held as `sim` stands (its lift where it is), so a stage is searched once for each state that matters.
const LowGravity = preload("res://core/physical/low_gravity.gd")
const WALKS := 8
## How a jump is steered, by thirds of its flight: 1 pushes on, 0 lets go, -1 pulls back.
const HABITS := [[1, 1, 1], [1, 0, 0], [0, 1, 1], [1, 1, -1], [0, 0, 1]]
const LONGEST := 260

## {surfaces: {id: cells reached}, cells, flights, ms}
static func reach(sim: RefCounted, slot: String, grid: int = 90, jumps: int = 8, habits: Array = HABITS.slice(0, 3)) -> Dictionary:
	var started := Time.get_ticks_msec()
	var first: Dictionary = sim._players[slot].duplicate(true)
	var seen: Dictionary = {_cell(first, grid): true}
	var waiting: Array = [first]
	var surfaces: Dictionary = {str(first.surface_id): 1}
	var flights := 0
	while not waiting.is_empty():
		var from: Dictionary = waiting.pop_back()
		var ends: Array = []
		for way in range(WALKS): ends.append(_play(sim, slot, from, _toward(way, WALKS), [1, 1, 1], false))
		for way in range(jumps):
			for habit: Array in habits: ends.append(_play(sim, slot, from, _toward(way, jumps), habit, true))
		flights += ends.size()
		for end: Dictionary in ends:
			if end.is_empty(): continue
			var cell := _cell(end, grid)
			if seen.has(cell): continue
			seen[cell] = true
			surfaces[str(end.surface_id)] = int(surfaces.get(str(end.surface_id), 0)) + 1
			waiting.append(end)
	sim._players[slot] = first
	sim.finished = false
	return {"surfaces": surfaces, "cells": seen.size(), "flights": flights, "ms": Time.get_ticks_msec() - started}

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
		var was := LowGravity.heights(sim)
		LowGravity.move(sim, frame, slot)
		LowGravity.settle(sim, slot, was)
		if not sim._drowned.is_empty():
			sim._drowned = {}
			return {}
		if sim._players[slot].has("air"): continue
		if jump or tick >= 7: break
	return sim._players[slot]
