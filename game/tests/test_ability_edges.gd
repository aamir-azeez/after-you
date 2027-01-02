extends "res://tests/ability_witness.gd"
## The Fishing rod against what every offered level draws: wherever a line goes in (kit/open_edge.gd reads the level's data),
## no drawn triangle stands between the rod's tip and the float, or over the float. A new level is held to it as it is.
const Stages = preload("res://tests/level_tools/level_stages.gd")
const OpenEdge = preload("res://presentation/kit/open_edge.gd")
const AbilityBack = preload("res://presentation/pip_wear/ability_back.gd")
## Centimetres between the spots a level is tried at, and how far (m) in from a floor's sides they start.
const EVERY := 75
const INSIDE := 15
## A line may brush a post's or a deck's corner at this share of the spots at most.
const BRUSHED := 0.02

func _suite() -> String:
	return "edges"

func _edges() -> void:
	for key: String in Registry.offered_keys():
		var level := Registry.definition(key)
		var entry: Dictionary = Stages.stages(key, level)[0]
		var world: Node3D = Registry.world_script(key).new()
		root.add_child(world)
		await world.load_level(level)
		await world.show_stage(entry.stage)
		world.present_history(entry.opening)
		var sim: RefCounted = Registry.simulation_script(key).new()
		_check(Registry.reset_simulation(sim, key, level, str(entry.stage.id), entry.opening, {}, "a", {}), "%s opens" % key)
		world.present(sim.step({}), true)
		for _frame in range(4): await process_frame
		var drawn: Array = []
		_gather(world.terrain, world.terrain, drawn)
		var lines := 0
		var blocked: Array = []
		for island: Dictionary in sim.level.islands:
			var rect: Array = island.rect_cm
			for x in range(int(rect[0]) + INSIDE, int(rect[2]), EVERY):
				for z in range(int(rect[1]) + INSIDE, int(rect[3]), EVERY):
					var feet := Vector3(x, int(island.height_cm), z) / 100.0
					# A different way to look at each spot, the same on every run.
					var spot := OpenEdge.line(world, feet, TAU * posmod(x * 7 + z * 13, 8) / 8.0)
					if spot == Vector3.INF: continue
					lines += 1
					var out := Vector3(spot.x - feet.x, 0.0, spot.z - feet.z).normalized()
					var tip := feet + out * AbilityBack.BARE_OUT + Vector3.UP * (AbilityBack.BARE_HIGH + 0.05)
					if _blocked(drawn, tip, spot + Vector3.UP * 0.08) or _blocked(drawn, spot + Vector3.UP * 0.9, spot + Vector3.UP * 0.08): blocked.append([island.id, x, z])
		_check(lines > 0, "%s has an edge to fish from" % key)
		_check(blocked.size() <= ceili(lines * BRUSHED), "%s: every line is clear of what is drawn (%d of %d are not: %s)" % [key, blocked.size(), lines, str(blocked.slice(0, 6))])
		world.queue_free()
		await process_frame

## Every shown mesh under `node` as [its triangles, the way into its own space, its box in `space`].
func _gather(node: Node, space: Node3D, found: Array) -> void:
	if node is Node3D and not (node as Node3D).visible: return
	var into := space.global_transform.affine_inverse()
	if node is MeshInstance3D: _add((node as MeshInstance3D).mesh, [into * (node as Node3D).global_transform], found)
	elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
		var many := (node as MultiMeshInstance3D).multimesh
		var shown := many.instance_count if many.visible_instance_count < 0 else many.visible_instance_count
		_add(many.mesh, range(shown).map(func(index: int) -> Transform3D: return into * (node as Node3D).global_transform * many.get_instance_transform(index)), found)
	for child: Node in node.get_children(): _gather(child, space, found)

func _add(mesh: Mesh, places: Array, found: Array) -> void:
	var triangles := mesh.generate_triangle_mesh() if mesh != null else null
	if triangles == null: return
	for place: Transform3D in places: found.append([triangles, place.affine_inverse(), place * mesh.get_aabb()])

func _blocked(drawn: Array, from: Vector3, to: Vector3) -> bool:
	return drawn.any(func(one: Array) -> bool: return (one[2] as AABB).intersects_segment(from, to) and not (one[0] as TriangleMesh).intersect_segment(one[1] * from, one[1] * to).is_empty())
