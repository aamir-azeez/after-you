extends SceneTree
## A Home keepsake's ride pressed again as its last ride eases back to rest
## (presentation/home_keepsake_layer.gd).
const World = preload("res://presentation/island_world.gd")
const Stage = preload("res://presentation/home_stage.gd")
const Catalog = preload("res://services/home_keepsake_catalog.gd")
const HardMode = preload("res://services/hard_mode.gd")
const HomeLayout = preload("res://presentation/home_layout.gd")
const Main = preload("res://main.gd")
## The looks: [name, with a friend, Hard solo, Hard together].
const LOOKS := [["base", false, false, false], ["together", true, false, false], ["hard", false, true, false], ["together hard", true, true, true]]
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	await _check_ride_press()
	print("KEEPSAKE RIDE PRESS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A world and a Home stage showing `families`' keepsakes in one look.
func _home(look: Array, families: Array) -> Dictionary:
	Stage._retained_view.clear()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var world := World.new()
	viewport.add_child(world)
	world.load_level(HomeLayout.LEVEL)
	world.set_process(false)
	var stage := Stage.new()
	var theme_source := Main.new()
	theme_source._build_theme()
	stage.theme = theme_source.ui_theme
	theme_source.free()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var items: Array[Dictionary] = []
	for item: Dictionary in Catalog.all():
		if not item.family in families: continue
		var earned := item.duplicate(true)
		earned.solo = true
		earned.friend = bool(look[1])
		items.append(earned)
	var hard := {}
	if look[2]:
		for key: String in HardMode.eligible_keys(): hard[key] = {"solo": true, "together": bool(look[3])}
	stage.configure(world, func() -> bool: return true, items)
	stage.set_hard(hard, true)
	viewport.add_child(stage)
	stage.set_process(false)
	for frame in range(6):
		await process_frame
		stage._process(0)
	var layer: Node3D = stage._keepsake_layer
	var until := Time.get_ticks_msec() + 8000
	while layer.settling() and Time.get_ticks_msec() < until: await process_frame
	return {"viewport": viewport, "world": world, "stage": stage, "layer": layer}

func _close(home: Dictionary) -> void:
	if is_instance_valid(home.stage): home.stage.free()
	home.viewport.free()
	await process_frame

## A ride's action pressed again away from its start while its last ride eases
## back to rest (the Giant Steps from beside them, the Rolling Rail and the Turn
## of the Tide from where their last ride landed): the press counts, and the pip
## hops round to the start again (ride_approach.gd) and rides.
func _check_ride_press() -> void:
	# Whether its ride leaves parts to ease back (the Rolling Rail's cart rolls
	# home on its own, so a press after it simply plays again).
	for ride: Array in [["high-and-low", true], ["rolling-home", false], ["turn-of-the-tide", true]]:
		var id: String = ride[0]
		var home := await _home(LOOKS[3], [id])
		var layer: Node3D = home.layer
		var stage: Control = home.stage
		var spirit: Node3D = home.world.actors.a
		stage._explore_button.pressed.emit()
		var placed: Transform3D = layer.slot_transform(id)
		var builder: RefCounted = layer._builders[id]
		var state: Dictionary = layer.current_props()[id].state
		var offers := func(at: Vector3) -> bool: return layer.walkable(at) and layer.nearest(at, Stage.EXPLORE_NOTICE) == id and builder.ride_start(state, placed.affine_inverse() * at) != null
		var beside := Vector3.INF
		for x in range(-14, 13):
			var at := placed * Vector3(x * 0.2, 0, 0.0)
			if absf(x * 0.2) > 1.0 and offers.call(at):
				beside = at
				break
		_check(beside.is_finite(), "There is a spot beside %s that offers its ride away from its start" % id)
		if not beside.is_finite():
			await _close(home)
			continue
		var settled := false
		var from := beside
		for pass_index in range(2):
			spirit.position = from
			spirit.reset_motion()
			layer.select_id(id)
			var pressed: bool = layer.play(id, spirit)
			var anim: RefCounted = layer._play.get("anim")
			var goal: Vector3 = builder.ride_start(state, placed.affine_inverse() * from)
			_check(pressed and layer.riding() and anim != null and (anim.rider_from as Vector3).is_equal_approx(goal), "%s pressed from %s hops round to its start first (pass %d, pressed as it eased back: %s)" % [id, placed.affine_inverse() * from, pass_index, settled])
			if not pressed: break
			var tween: Tween = layer._play.tween
			var frames := 0
			while layer.playing() and not layer._play.settling and frames < 600:
				frames += 1
				tween.custom_step(1.0 / 30.0)
			settled = layer.playing() and layer._play.settling
			if pass_index == 0 and ride[1]: _check(settled, "%s eases back to rest after its ride, where the next press lands" % id)
			_check(not layer.riding(), "and lands the pip (%s pass %d)" % [id, pass_index])
			# Pressed again from where it landed, if that is away from its start
			# (the rail and the tide land past it; the steps land in front).
			if offers.call(spirit.position): from = spirit.position
			if pass_index == 0 and id != "high-and-low": _check(from != beside, "%s is pressed again from where its ride landed" % id)
		layer.stop_play()
		await _close(home)
