extends SceneTree
## Scratch: every step of space-02's ROUTE, with where all stands.
const Play = preload("res://tests/space/play.gd")
const Space = preload("res://content/space/levels.gd")
const Low = preload("res://core/physical/low_gravity.gd")
const Registry = preload("res://services/chapter_registry.gd")
const KEY := "space-02@1"
const Reach = preload("res://tests/space/reach.gd")
var _tried: Dictionary = {}

func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var level := Registry.definition(KEY)
	var begin := Registry.initial_checkpoint(KEY)
	for spot: Dictionary in level.item_spots: print("SPOT %s %s %s" % [spot.id, spot.position_cm, spot.surface_id])
	for stage: Dictionary in level.stages:
		var made: Array = []
		var turns: Array = Space.route(KEY).get(stage.id, {}).get("turns", [])
		for index in range(turns.size()):
			var sim: RefCounted = Play.turn(KEY, str(stage.id), made, begin.duplicate(true)).sim
			print("== %s turn %d, prior %s, error %s" % [stage.id, index + 1, sim._prior.get("duration_ticks", 0), sim.error])
			if str(stage.id) == "throw-first" and index == 9:
				for _i in range(30):
					sim.step({"move_x": -1.0, "move_z": 0.0})
					print("PROBE %s %s %s ev %s" % [sim.tick, sim._players.p1, sim._players.p0, sim._events])
			for step: Array in turns[index]:
				var problem := Play.steps(sim, [step])
				_say(sim, JSON.stringify(step), problem)
				_break(sim, str(stage.id), index)
			for _tick in range(3000):
				if sim.finished or (index < turns.size() - 1 and (index == 0 or sim.can_pass())): break
				sim.step({})
			_say(sim, "END finished %s complete %s commit %s %s" % [sim.finished, sim.complete, sim.can_commit(), sim.commit_reason()], "")
			if index > 0 and index < turns.size() - 1 and sim.can_pass(): sim.pass_turn()
			made.append(sim.export_recording())
		var last: RefCounted = null
		if made.size() > 1:
			var derived: Dictionary = Registry.simulation_script(KEY).derive_checkpoint(level, JSON.parse_string(JSON.stringify(begin)), JSON.parse_string(JSON.stringify(made[0])), JSON.parse_string(JSON.stringify(made[-1])), made.slice(1, made.size() - 1).map(func(t: Dictionary) -> Dictionary: return JSON.parse_string(JSON.stringify(t))))
			print("CHECKPOINT %s %s" % [derived.valid, derived.get("error", "")])
			if not derived.valid: break
			begin = derived.checkpoint
	print("SPACE TRACE: done")
	quit(1)
## Where each pip gets by jumping, off a head too, with each piece as it stands now.
func _break(sim: RefCounted, stage: String, _index: int) -> void:
	if sim.finished: return
	var open: Array = sim._routes.keys().filter(func(id: Variant) -> bool: return bool(sim._routes[id]))
	var floors: Array = sim.stage.get("floors", []) if sim.stage.has("floors") else sim.level.islands.map(func(i: Dictionary) -> String: return str(i.id))
	for slot: String in ["p0", "p1"]:
		var from := str(sim._players[slot].surface_id)
		if from.is_empty(): continue
		var at := "%s %s %s from %s" % [stage, open, slot, from]
		if _tried.has(at): continue
		_tried[at] = true
		for boost: bool in [false, true]:
			var could: Array = Reach.closure(sim, [from], boost).keys().filter(func(id: String) -> bool: return not id.begins_with("on:"))
			var line := "BREAK %s %s: could %s" % [at, "head" if boost else "alone", could]
			var top := {"the-big-pile": "balcony", "throw-first": "roof", "the-moons-doorstep": "moon"}[stage] as String
			if top in could and from != top and from != "step":
				var got: Dictionary = Reach.reach(sim, slot, 120, 8, [[1, 1, 1]], boost)
				line += " | really %s (%d ms)" % [got.surfaces.keys().filter(func(id: String) -> bool: return not id.begins_with("on:")), got.ms]
			print(line)

func _say(sim: RefCounted, what: String, problem: String) -> void:
	var a := Low.actual(sim, "p0")
	var b := Low.actual(sim, "p1")
	var item: Dictionary = sim._mechanisms.items.get("lantern", {})
	var open: Array = sim._routes.keys().filter(func(id: Variant) -> bool: return bool(sim._routes[id]))
	print("%5d %-42s %s | p0 %s %s | p1 %s %s | lantern %s%s (%s,%s) | %s" % [sim.tick, what.left(80), "!! " + problem if not problem.is_empty() else "", a, sim._players.p0.surface_id, b, sim._players.p1.surface_id, item.get("holder", ""), item.get("spot", ""), item.get("x"), item.get("z"), open])
