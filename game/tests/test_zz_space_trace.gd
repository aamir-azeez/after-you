extends SceneTree
## Scratch: every step of a slot's ROUTE and ALSO, with where all stands.
const Play = preload("res://tests/space/play.gd")
const Space = preload("res://content/space/levels.gd")
const Low = preload("res://core/physical/low_gravity.gd")
const Registry = preload("res://services/chapter_registry.gd")
const KEY := "space-07@1"
var item := ""
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var level := Registry.definition(KEY)
	var begin := Registry.initial_checkpoint(KEY)
	item = str(level.items[0].id)
	for spot: Dictionary in level.item_spots: print("SPOT %s %s %s" % [spot.id, spot.position_cm, spot.surface_id])
	for stage: Dictionary in level.stages:
		var also: Dictionary = Space._own(KEY, "ALSO", {})
		for other: Dictionary in also.get(stage.id, []): _plan(level, stage, str(other.name), other.turns, begin)
		var derived := _plan(level, stage, "ROUTE", Space.route(KEY).get(stage.id, {}).get("turns", []), begin)
		if not derived.get("valid", false): break
		begin = derived.checkpoint
	print("FAIL SPACE TRACE: done")
	quit(1)
func _plan(level: Dictionary, stage: Dictionary, name: String, turns: Array, begin: Dictionary) -> Dictionary:
	var made: Array = []
	for index in range(turns.size()):
		var sim: RefCounted = Play.turn(KEY, str(stage.id), made, begin.duplicate(true)).sim
		print("FAIL == %s, %s, turn %d, prior %s, error %s" % [stage.id, name, index + 1, sim._prior.get("duration_ticks", 0), sim.error])
		_say(sim, "START", "")
		for step: Array in turns[index]:
			var problem := Play.steps(sim, [step])
			_say(sim, JSON.stringify(step), problem)
		for _tick in range(3000):
			if sim.finished or (index < turns.size() - 1 and (index == 0 or sim.can_pass())): break
			sim.step({})
		_say(sim, "END finished %s complete %s commit %s %s" % [sim.finished, sim.complete, sim.can_commit(), sim.commit_reason()], "")
		if index > 0 and index < turns.size() - 1 and sim.can_pass(): sim.pass_turn()
		made.append(sim.export_recording())
	if made.size() < 2: return {}
	var derived: Dictionary = Registry.simulation_script(KEY).derive_checkpoint(level, _json(begin), _json(made[0]), _json(made[-1]), made.slice(1, made.size() - 1).map(_json))
	print("FAIL CHECKPOINT %s %s" % [derived.valid, derived.get("error", "")])
	return derived
static func _json(value: Dictionary) -> Dictionary: return JSON.parse_string(JSON.stringify(value))
func _say(sim: RefCounted, what: String, problem: String) -> void:
	var a := Low.actual(sim, "p0")
	var b := Low.actual(sim, "p1")
	var held: Dictionary = sim._mechanisms.get("items", {}).get(item, {})
	var open: Array = sim._routes.keys().filter(func(id: Variant) -> bool: return bool(sim._routes[id]))
	print("FAIL %5d %-34s %s | p0 %s %s | p1 %s %s | %s%s (%s,%s) | %s" % [sim.tick, what.left(80), "!! " + problem if not problem.is_empty() else "", a, sim._players.p0.surface_id, b, sim._players.p1.surface_id, held.get("holder", ""), held.get("spot", ""), held.get("x"), held.get("z"), open])
