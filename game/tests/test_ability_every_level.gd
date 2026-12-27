extends "res://tests/ability_witness.gd"
## The Squirter and the Fishing rod in every level the game offers (the registry's, never a hand list), on the simulation
## and the world that level really plays with, at every stage the fixtures can open: the aim draws the flight the squirt
## flies, the water changes nothing, a line goes in at an edge and brings something up, and the turn plays back the same.
const Stages = preload("res://tests/level_tools/level_stages.gd")
const AIM := [40, 45]

func _suite() -> String:
	return "everylevel"

func _everylevel() -> void:
	var families := {}
	for key: String in Registry.offered_keys():
		var definition := Registry.definition(key)
		var opened := 0
		for entry: Dictionary in Stages.stages(key, definition):
			if (entry.opening as Dictionary).is_empty(): continue
			opened += 1
			var named := "%s %s" % [key, entry.stage.id]
			_squirts(key, definition, entry, named)
			_fishes(key, definition, entry, named)
		_check(opened > 0, "%s opens a stage" % key)
		families[Registry.simulation_path(key)] = true
	_check(families.size() == Registry.Families.ROWS.size(), "Every family's simulation is played (%s)" % str(families.keys()))

func _opened(key: String, definition: Dictionary, entry: Dictionary, recording: Dictionary = {}) -> RefCounted:
	var sim: RefCounted = Registry.simulation_script(key).new()
	_check(Registry.reset_simulation(sim, key, definition, str(entry.stage.id), entry.opening, {}, "a", recording) and sim.wears_abilities(), "%s %s opens and wears abilities" % [key, entry.stage.id])
	return sim

func _squirts(key: String, definition: Dictionary, entry: Dictionary, named: String) -> void:
	var wet := _opened(key, definition, entry)
	var dry := _opened(key, definition, entry)
	var slot := str(wet.active_slot)
	_wear(wet, Catalog.SQUIRTER, 1)
	_wear(dry, "")
	_check(wet.ability_refusal() == &"", "%s: the Squirter is ready" % named)
	var path: Dictionary = wet.squirt_path(slot, AIM[0], AIM[1])
	var last: Dictionary = path.points[-1]
	# Where this level's own world draws it, through the aim's own call.
	var app := Preview.new()
	app.sim = wet
	app.world = Registry.world_script(key).new()
	app.world.terrain = Node3D.new()
	root.add_child(app.world.terrain)
	var drawn: Dictionary = app.ability_turn.aim_path(AIM[0], AIM[1], slot)
	_check(drawn.points.size() == path.points.size() and drawn.points[-1].is_equal_approx(Vector3(last.x, last.height, last.z) / 100.0), "%s: its world draws the aim where the water lands" % named)
	app.world.terrain.free()
	app.world.free()
	app.free()
	_check(_use(wet, AIM) and wet.ability_view()[slot].has("shot"), "%s: it squirts" % named)
	dry.step({})
	var landed := ""
	var same := true
	for _step in range(path.points.size()):
		for event: String in wet.step({}).events:
			if event.begins_with("splashed:"): landed = event
		dry.step({})
		same = same and _world_hash(wet) == _world_hash(dry)
	_check(landed == "splashed:%s:%d:%d:%d" % [slot, last.x, last.z, last.height], "%s: the water lands where the aim showed (%s)" % [named, landed])
	_check(same, "%s: the water changes nothing on any tick" % named)

func _fishes(key: String, definition: Dictionary, entry: Dictionary, named: String) -> void:
	var sim := _opened(key, definition, entry)
	var slot := str(sim.active_slot)
	_wear(sim, Catalog.FISHING_ROD, 1)
	var walked: bool = sim.ability_refusal() == &""
	# A stage may open with its item in the pip's hands: it is put down first.
	var held: String = sim._held_item(slot)
	if not held.is_empty():
		_check(sim.ability_refusal() == Abilities.HANDS_FULL, "%s: full hands cast nothing" % named)
		sim._item_back(held, slot, sim._players[slot])
	if not walked: _to_an_edge(sim, slot, definition)
	_check(sim.ability_refusal() == &"", "%s: some edge takes a line (%s)" % [named, sim.ability_refusal()])
	if sim.ability_refusal() != &"": return
	var at := int(sim.tick)
	_check(_use(sim) and sim.ability_view()[slot].has("cast"), "%s: it casts" % named)
	var seen := {}
	_steps(sim, Abilities.REEL_TICKS, seen)
	var caught := ["caught:%s:%d" % [slot, Abilities.catch_of(str(entry.opening.checkpoint_hash), slot, at)], "hurrah:" + slot]
	var ends := at + Abilities.REEL_TICKS
	_check(seen.has(ends) and caught.all(func(event: String) -> bool: return event in seen[ends]), "%s: the catch comes up %s" % [named, str(seen)])
	# A pip put at the edge by hand has no record to play back; the ones that start at one do.
	if not walked: return
	var record := _export(sim)
	var again := _opened(key, definition, entry, record)
	var played := {}
	for input: Dictionary in Registry.simulation_script(key).expand_recording_inputs(record):
		var state: Dictionary = again.step(input)
		if not state.events.is_empty(): played[int(again.tick)] = state.events.duplicate()
	_check(played.get(ends) == seen[ends], "%s: played back it is the same catch" % named)

func _steps(sim: RefCounted, count: int, seen: Dictionary) -> void:
	for _step in range(count):
		var state: Dictionary = sim.step({})
		if not state.events.is_empty(): seen[int(sim.tick)] = state.events.duplicate()

## Stands the pip on the first island edge a line goes in from.
func _to_an_edge(sim: RefCounted, slot: String, definition: Dictionary) -> void:
	for island: Dictionary in definition.islands:
		var rect: Array = island.rect_cm
		var middle := [(int(rect[0]) + int(rect[2])) / 2, (int(rect[1]) + int(rect[3])) / 2]
		for spot: Array in [[int(rect[0]) + 20, middle[1]], [int(rect[2]) - 20, middle[1]], [middle[0], int(rect[1]) + 20], [middle[0], int(rect[3]) - 20]]:
			sim._players[slot].merge({"x": spot[0], "z": spot[1], "height": int(island.height_cm), "surface_id": str(island.id)}, true)
			if sim.ability_refusal() == &"": return

func _world_hash(sim: RefCounted) -> String:
	var world: Dictionary = sim.save_world()
	world.erase("abilities")
	return Runtime.Canonical.digest(world)
