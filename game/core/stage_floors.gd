extends RefCounted
## A stage's "floors": [island ids] are the only floors it has: the level's others, and the crossings that end on them, are
## neither drawn nor stood on, so each stage can be a place of its own (a page of a book) and nobody jumps back into one
## that is over. A stage without the field has the whole level, as always. Read in the two places a stage's own level is
## put together: the simulation (core/physical/runtime.gd) and the world's view (core/cooperative/stage_catalog.gd).

const Typed = preload("res://services/typed_values.gd")

## Leaves in `level` (a copy) only what `stage` stands on.
static func keep(level: Dictionary, stage: Dictionary) -> void:
	if not stage.has("floors"): return
	level["islands"] = level.islands.filter(func(island: Dictionary) -> bool: return str(island.id) in stage.floors)
	for kind: String in ["bridges", "stairs"]:
		level[kind] = level.get(kind, []).filter(func(route: Dictionary) -> bool: return str(route.from_surface) in stage.floors and str(route.to_surface) in stage.floors)

## `level` as `stage` is played on: itself, or a copy with only the stage's floors.
static func of(level: Dictionary, stage: Dictionary) -> Dictionary:
	if not stage.has("floors"): return level
	var kept := level.duplicate()
	keep(kept, stage)
	return kept

## Whether `simulation` still stands on `stage` of `level` as a turn started there does: what a save checks, alone and in a
## room, before it keeps the turn.
static func plays(simulation: RefCounted, level: Dictionary, stage: Dictionary) -> bool:
	return Typed.same(simulation.get("level"), of(level, stage)) and Typed.same(simulation.get("stage"), stage)
