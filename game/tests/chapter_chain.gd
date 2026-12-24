extends RefCounted
## A registered chapter's recorded chain, read from its stage fixtures
## (golden_support.gd fixture_prefixes): every stage's turns in order, the
## checkpoint each stage starts from, and each later turn as a receiver
## against the turn before it.
const RecordedRules = preload("res://tests/recorded_rules.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Golden = preload("res://tests/golden_support.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")

## {"definition", "checkpoints" (initial first, then one per finished stage),
## "pairs": [{"a" (first turn), "b" (last turn), "turns"}]}.
static func read(key: String) -> Dictionary:
	var level := Registry.definition(key)
	var names := Golden.fixture_prefixes(key)
	var result := {"definition": level, "checkpoints": [Golden.fixture(names.chapter + "initial-checkpoint.json")], "pairs": []}
	for stage: Dictionary in level.stages:
		var turns: Array = []
		for letter in OpenTurns.LETTERS:
			var turn := Golden.fixture(names.stages + str(stage.id) + "-" + letter + ".json")
			if turn.is_empty(): break
			turns.append(turn)
		result.pairs.append({"a": turns[0], "b": turns[-1], "turns": turns})
		result.checkpoints.append(Golden.fixture(names.stages + str(stage.id) + "-checkpoint.json"))
	return result

## Every later turn of every stage: {"stage_index", "at" (the stage's
## checkpoint), "prior" (the turn before it), "turn", "earlier" (the turns
## before that one)}.
static func receivers(chain: Dictionary) -> Array:
	var result: Array = []
	for index in range(chain.pairs.size()):
		var turns: Array = chain.pairs[index].turns
		for turn in range(1, turns.size()):
			result.append({"stage_index": index, "at": chain.checkpoints[index], "prior": turns[turn - 1], "turn": turns[turn], "earlier": turns.slice(0, turn - 1)})
	return result

## A simulation of `key` standing at the start of receiver `item` (receivers()).
static func receiver(key: String, level: Dictionary, item: Dictionary) -> RefCounted:
	var sim: RefCounted = Registry.simulation_script(key).new()
	var stage_id := str(level.stages[int(item.stage_index)].id)
	sim.catch_assistance = bool(item.turn.get("catch_assistance", true))
	Registry.reset_simulation(sim, key, level, stage_id, item.at, item.prior, "b", item.turn, item.earlier)
	return sim
