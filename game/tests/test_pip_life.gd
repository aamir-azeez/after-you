extends SceneTree
## Everything show-only that happens to a pip runs from one list on Home and in the levels (kit/pip_life.gd): a bonk's
## stars, a teeter, an impact and the butterflies (kit/butterflies.gd) come and go the same way in both. A pip that stands
## still gets a butterfly and loses it as it moves; none under a talk, with Small animals off, or in the levels it does not fit.
const World = preload("res://presentation/island_world.gd")
const Stage = preload("res://presentation/home_stage.gd")
const HomeLayout = preload("res://presentation/home_layout.gd")
const Main = preload("res://main.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Policy = preload("res://services/graphics_policy.gd")
const Butterflies = preload("res://presentation/kit/butterflies.gd")
const Spirit = preload("res://presentation/spirit_visual.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const WearFit = preload("res://presentation/kit/wear_fit.gd")
const Impacts = preload("res://presentation/kit/impacts.gd")
const LEVEL := "relay-isles@3"
const FRAME := 1.0 / 30.0
## Looks and levels no butterfly fits: dusk has its fireflies, fog and space none, and a house is indoors.
const NONE := ["fog-marsh", "the-wishing-well", "turn-of-the-tide", "a-house-for-two"]
var checks := 0
var failures := 0
## How long a pip stands before a butterfly is on it, on Home and in the level: one list, one clock.
var _landed: Array[int] = []

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	await _home()
	await _level()
	_check(_landed.size() == 2 and absi(_landed[0] - _landed[1]) <= int(5.0 / FRAME), "Both worlds bring one by the same clock: %s frames" % [_landed])
	await _where()
	_perches()
	print("PIP LIFE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _home() -> void:
	Stage._retained_view.clear()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1560, 720)
	root.add_child(viewport)
	var world := World.new()
	viewport.add_child(world)
	world.load_level(HomeLayout.LEVEL)
	# As main.gd opens it, the orange pip holding the level's seed, which Home puts away.
	world.present(HomeLayout.opening(), true)
	world.set_process(false)
	var stage := Stage.new()
	var themed := Main.new()
	themed._build_theme()
	stage.theme = themed.ui_theme
	themed.free()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.configure(world, func() -> bool: return true, [] as Array[Dictionary])
	viewport.add_child(stage)
	stage.set_process(false)
	for _frame in range(6):
		await process_frame
		stage._process(0)
	for role: String in stage._rests: stage._rests[role] = 1000.0
	var frame := func() -> void:
		world._process(FRAME)
		stage._process(FRAME)
	var go := func(role: String) -> void:
		stage._rests[role] = 0.0
		stage._goals[role] = world.actors[role].position + Vector3(0.6, 0, 0)
	var stay := func(role: String) -> void: stage._rests[role] = 1000.0
	_same_list("Home", world, frame, go, stay)
	# A kick sways Home's own framing once, and Home gone, everything has ended.
	var rig: Node = world.camera_exploration
	rig.kick(1.0, 3, 0.4)
	_check(rig.shaking(), "Home's view takes a kick, as a level's does")
	stage._process(0)
	var plain: Vector3 = world.camera.position
	stage._process(0)
	rig._process(FRAME)
	var sway: float = (rig._sway() * world.camera.size).length()
	_check(sway > 0.0 and is_equal_approx(world.camera.position.distance_to(plain), sway), "A kick sways Home's view once")
	rig.restore_frame()
	_check(world.camera.position.is_equal_approx(plain), "Home frames its view without the kick")
	world.pip_life.bonk.bonk("a", "b")
	stage.free()
	_check(world.pip_life.bonk._bursts.is_empty(), "Leaving Home ends what was going on")
	viewport.free()

func _level() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1560, 720)
	root.add_child(viewport)
	var world: Node3D = Registry.world_script(LEVEL).new()
	viewport.add_child(world)
	world.configure_camera_exploration(func() -> bool: return false, func(_point: Vector2) -> bool: return false)
	var level := Registry.definition(LEVEL)
	world.load_level(level)
	world.set_process(false)
	var sim: RefCounted = Registry.simulation_script(LEVEL).new()
	Registry.reset_simulation(sim, LEVEL, level, str(level.stages[0].id), Registry.initial_checkpoint(LEVEL), {}, "a")
	world.present(sim.snapshot(), true)
	var frame := func() -> void: world._process(FRAME)
	var go := func(role: String) -> void: world.actor_targets[role] = world.actors[role].position + Vector3(0.6, 0, 0)
	var stay := func(role: String) -> void: world.actor_targets[role] = world.actors[role].position
	_same_list("A level", world, frame, go, stay)
	viewport.free()

## The one list, driven by `frame` (one frame of the whole world), a pip sent off by `go` and stopped by `stay`.
func _same_list(where: String, world: Node3D, frame: Callable, go: Callable, stay: Callable) -> void:
	var one: String = world.actors.keys()[0]
	var two: String = world.actors.keys()[1]
	var life: RefCounted = world.pip_life
	var flies: RefCounted = life.butterflies
	Policy.apply(world, {"graphics_quality": "balanced"})
	_check(flies.count() > 0, "%s has butterflies: %d at %d flowers" % [where, flies.count(), flies._haunts.size()])
	# One lands on a pip that stands still.
	var waited := 0
	while flies.on(one) == null and waited < 600:
		frame.call()
		waited += 1
	_landed.append(waited)
	_check(flies.on(one) != null and waited * FRAME >= Butterflies.STILL and waited * FRAME <= Butterflies.STILL + float(Butterflies.COMING.most) + 0.5, "%s: one sits on a pip that stands still, after %.1f s" % [where, waited * FRAME])
	for _frame in range(60): frame.call()
	var head: Transform3D = (world.actors[one].head as Node3D).global_transform
	if flies.on(one) != null: _check(((head * flies._flies.filter(func(fly: RefCounted) -> bool: return fly.role == one)[0].perch) as Vector3).distance_to(flies.on(one).global_position) < 0.02, where + ": it rides on the head as it breathes")
	_check(flies._flies.filter(func(fly: RefCounted) -> bool: return fly.role == one).size() == 1, where + ": one a pip")
	# It goes as the pip goes, at once and for good.
	go.call(one)
	frame.call()
	frame.call()
	frame.call()
	_check(flies.on(one) == null, where + ": it flies off as the pip moves")
	for _frame in range(60): frame.call()
	stay.call(one)
	for _frame in range(30): frame.call()
	_check(flies.on(one) == null and world.actors[one].calm(), where + ": a pip that has just stopped has none")
	# The moments.
	life.bonk.bonk(one, two)
	_check(life.bonk._bursts.size() == 1 and not world.actors[one].calm(), where + ": a bonk has its stars")
	for _frame in range(90): frame.call()
	_check(life.bonk._bursts.is_empty(), where + ": the stars go out by themselves")
	var heard := [0]
	var count := func(_role: String) -> void: heard[0] += 1
	world.teetered.connect(count)
	for _frame in range(20): life.held_at_drop(one, FRAME, Vector2(0.1, 0.0), Vector2.ZERO, true)
	_check(heard[0] == 1 and not world.actors[one].calm(), "%s: held at a drop it teeters, once: %d" % [where, heard[0]])
	world.teetered.disconnect(count)
	for _frame in range(60): frame.call()
	# A talk or a scene has the picture.
	world.set_ending_quiet(true, true)
	for _frame in range(40): frame.call()
	_check(life.quiet and flies._flies.all(func(fly: RefCounted) -> bool: return not fly.node.visible), where + ": none is about under a talk or a scene")
	world.set_ending_quiet(true)
	world.set_ending_quiet(false)
	_check(life.quiet, where + ": a talk inside a scene keeps them off till both are done")
	world.set_ending_quiet(false, true)
	for _frame in range(40): frame.call()
	_check(not life.quiet and flies._flies.all(func(fly: RefCounted) -> bool: return fly.node.visible), where + ": they come back after it")
	# Reduce motion: they sit on their flowers.
	world.reduced_motion = true
	frame.call()
	var at: Array = flies._flies.map(func(fly: RefCounted) -> Transform3D: return fly.node.transform)
	for _frame in range(300): frame.call()
	_check(flies.on(one) == null and at == flies._flies.map(func(fly: RefCounted) -> Transform3D: return fly.node.transform), where + ": Reduce motion rests them on their flowers")
	world.reduced_motion = false
	# The graphics setting.
	Policy.apply(world, {"graphics_quality": "low"})
	frame.call()
	_check(flies.count() == 0 and flies._flies.is_empty(), where + ": Small animals off means none")
	Policy.apply(world, {"graphics_quality": "balanced"})
	frame.call()
	_check(flies._flies.size() == flies.count() and flies.count() > 0, where + ": and on brings them back")

## Every latest level's stages: where they fly is worked out from its look and its flowers.
func _where() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(320, 180)
	root.add_child(viewport)
	for key: String in Registry.offered_keys():
		var world: Node3D = Registry.world_script(key).new()
		viewport.add_child(world)
		world.set_process(false)
		var level := Registry.definition(key)
		world.load_level(level)
		var counts: Array[int] = []
		for stage: Dictionary in level.get("stages", [{}]):
			if not stage.is_empty(): await world.show_stage(stage)
			counts.append(world.pip_life.butterflies.count())
		print("BUTTERFLIES %s %s %s" % [key, world.look_name(), counts])
		if key.get_slice("@", 0) in NONE: _check(counts.all(func(count: int) -> bool: return count == 0), "%s has none: %s" % [key, counts])
		world.free()
	viewport.free()

## With every hat on, one sits on something that is there, up on the head or the hat, and nothing solid stands above it.
func _perches() -> void:
	var pip := Spirit.new()
	root.add_child(pip)
	for hat: String in [""] + Catalog.ids().filter(func(id: String) -> bool: return Catalog.slot(id) == "hat" and Catalog.drawable(id)):
		pip.wear({} if hat.is_empty() else {"hat": hat})
		var began := Time.get_ticks_usec()
		var perch: Vector3 = Butterflies.perch_on(pip)
		var took := Time.get_ticks_usec() - began
		var above := 0.0
		for part: MeshInstance3D in WearFit.solid_meshes(pip.upper_body):
			if not part.is_visible_in_tree(): continue
			var shape: TriangleMesh = part.mesh.generate_triangle_mesh()
			if shape == null: continue
			var place: Transform3D = WearFit.relative(pip.upper_body, part).affine_inverse() * WearFit.relative(pip.upper_body, pip.head)
			var up: Vector3 = (place.basis * Vector3.UP).normalized()
			for side: Vector3 in [Vector3.ZERO, Vector3(0.08, 0, 0), Vector3(-0.08, 0, 0)]:
				var hit := shape.intersect_ray(place * (perch + side + Vector3(0, 0.02, 0)), up)
				if not hit.is_empty(): above = maxf(above, (place.affine_inverse() * (hit.position as Vector3)).y - perch.y)
		print("PERCH %s %.2v %d us, above %.2f" % [hat, perch, took, above])
		_check(perch.y > 0.1 and above < 0.05, "%s: a butterfly sits clear of it, at %.2v (%.2f m above)" % [hat if hat else "A bare head", perch, above])
	pip.free()
