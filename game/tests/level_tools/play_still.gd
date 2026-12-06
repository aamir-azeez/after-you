extends SceneTree
## Stills of a stage's real world at moments the engine itself plays to: a live
## pip walked, tapped and waited through the stage from its opening checkpoint
## (cooperative_witness.gd's walk, tap and wait_ticks), the world shown every
## tick, then the game's own follow camera put over a metre point. A rendered
## run on an invisible TEMP copy only (render_kit.gd); nothing reaches a save.
##   --key=<chapter key> --stage=<stage id> --out=<folder>
##   --steps="walk:x,z;tap;wait:ticks;frames:n;put:item,spot;shot:name:x,y,z:size;..."
## walk and wait are in cm and ticks; tap presses the one action button; frames
## runs n world frames (a bridge winding in, a drum turning); put sets an item
## at an item spot (a stage's earlier turns' work, for a still of what follows);
## shot saves name.png with the follow camera over the metre point x,y,z, the
## view `size` metres tall. Plays one pip alone, so what needs the friend's turn
## (the stage's checkpoint of the other pip) is shown with put.
const Kit = preload("res://tests/level_tools/render_kit.gd")
const Stages = preload("res://tests/level_tools/level_stages.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Walk = preload("res://tests/cooperative_witness.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var options := Kit.args()
	var layout := Kit.layout(options)
	if layout.has("error") or not options.has("out") or not options.has("stage") or not options.has("steps") or DisplayServer.get_name() == "headless":
		print("NOTE Give --key, --stage, --steps and --out on a rendered run")
		quit(2)
		return
	var key := str(layout.key)
	var level: Dictionary = layout.level
	var index := -1
	for i in range(level.stages.size()):
		if level.stages[i].id == str(options.stage): index = i
	if index < 0:
		print("NOTE no stage %s" % options.stage)
		quit(2)
		return
	var stage: Dictionary = level.stages[index]
	var checkpoint := Stages.checkpoint_before(key, level, index)
	var world: Node3D = Registry.world_script(key).new()
	root.add_child(world)
	world.configure_camera_exploration(func() -> bool: return false, func(_point: Vector2) -> bool: return false)
	await world.load_level(level)
	var sim: RefCounted = Registry.simulation_script(key).new()
	if not Registry.reset_simulation(sim, key, level, str(stage.id), checkpoint, {}, str(options.get("role", "a"))):
		print("NOTE the stage does not start: %s" % sim.error)
		quit(2)
		return
	await world.show_stage(stage)
	world.present_history(checkpoint)
	world.present(sim.snapshot(), true)
	await _settle(world)
	for step: String in str(options.steps).split(";", false):
		var parts := step.split(":")
		match parts[0]:
			"walk": Walk.walk(sim, _numbers(parts[1]))
			"tap": Walk.tap(sim)
			"wait": Walk.wait_ticks(sim, int(parts[1]))
			"put":
				var names := parts[1].split(",")
				sim._mechanisms.items[names[0]] = CarriedItems.at_spot(CarriedItems.spot(level, names[1]))
				sim.step({})
			"frames":
				for _frame in range(int(parts[1])): world._process(1.0 / 60.0)
			"shot":
				world.present(sim.snapshot())
				var look := _numbers(parts[2])
				world._follow_center = Vector3(look[0], look[1], look[2])
				world._follow_size = parts[3].to_float()
				world.process_mode = Node.PROCESS_MODE_DISABLED
				world._frame_follow()
				for _frame in range(4): await process_frame
				await RenderingServer.frame_post_draw
				Kit.save(root.get_texture().get_image(), str(options.out), "%s.png" % parts[1])
				world.process_mode = Node.PROCESS_MODE_INHERIT
		world.present(sim.snapshot())
	print("DONE")
	quit(0)

func _numbers(text: String) -> Array:
	return Array(text.split(",")).map(func(v: String) -> float: return v.to_float())

func _settle(world: Node3D) -> void:
	var guard := 0
	while world.scenery_settling() and guard < 600:
		await process_frame
		guard += 1
	for _frame in range(8): await process_frame
