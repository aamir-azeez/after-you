extends SceneTree
## The drift follow (cooperative_world.gd follow_drift, journey_world.gd
## _note_drifts, relay_preview.gd _input) on the witness level
## (tests/carried_items_level.gd, stage "drift": the wheel turned north sets the
## pipsport drifting from the eddy to the landing):
## - a current setting an item drifting (the simulation's item_drifted event, a
##   live tick) starts the camera following that item, and the camera's target
##   is the item, not the spirit;
## - it ends once the item rests, well inside DRIFT_FOLLOW, and the camera
##   goes back to the spirit;
## - an item that never rests is let go at DRIFT_FOLLOW;
## - live beside a friend's memory only the live spirit's own flips follow;
## - a snap (immediate present), a finished stage and an item with no body shown
##   follow nothing;
## - a fresh tap, key or stick move hands the camera back at once, while the
##   tap or finger that flipped the wheel (held through the drift) does not;
## - Reduce motion cuts to the item and back.
const World = preload("res://presentation/journey_world.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const Level = preload("res://tests/carried_items_level.gd")
const Preview = preload("res://relay_preview.gd")
const Joystick = preload("res://presentation/joystick.gd")
const FRAME := 1.0 / 60.0
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	await _world(false)
	await _world(true)
	_input_hand_back()
	print("DRIFT CAMERA: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _build(reduced: bool) -> Array:
	var level := Level.definition()
	var world: Node3D = World.new()
	world.descriptor_override = {"piece_styles": {"pipsport": "pipsport"}}
	root.add_child(world)
	world.reduced_motion = reduced
	world.set_process(false)
	await world.load_level(level)
	await world.show_stage(level.stages[1])
	var sim := Simulation.new()
	sim.simulation_version = int(level.simulation_version)
	sim._reset_trusted(level, "hand-up", Level.initial_checkpoint(level), {}, "a")
	return [world, sim]

## The drift stage with the pipsport resting in the eddy, the wheel south.
func _resting(sim: RefCounted) -> Dictionary:
	var state: Dictionary = sim.snapshot()
	state.stage_id = "drift"
	state.controls = {"current": "south"}
	state.mechanisms = state.mechanisms.duplicate(true)
	state.mechanisms.items.pipsport = {"holder": "", "spot": "eddy", "x": -40, "z": 300, "height": 0, "surface_id": ""}
	state.events = []
	return state

## The tick the wheel is turned north: the pipsport at the landing, drifting.
func _flipped(state: Dictionary) -> Dictionary:
	var next := state.duplicate(true)
	next.controls = {"current": "north"}
	next.mechanisms.items.pipsport = {"holder": "", "spot": "landing", "x": -160, "z": 300, "height": 0, "surface_id": "quay"}
	next.events = ["item_drifted:pipsport"]
	return next

func _world(reduced: bool) -> void:
	var tag := "Reduce motion: " if reduced else ""
	var built: Array = await _build(reduced)
	var world: Node3D = built[0]
	var sim: RefCounted = built[1]
	var resting := _resting(sim)
	world.present(resting, true)
	for _frame in range(30): world._advance_camera(FRAME)
	var pip_x: float = world._camera_center().x
	_check(not world.drifting(), tag + "Nothing is followed while the pipsport rests")
	# A snap shows the flip's result and follows nothing.
	world.present(_flipped(resting), true)
	_check(not world.drifting(), tag + "A snapped present follows no drift")
	world.present(resting, true)
	# A live tick that flips the wheel starts the follow on that item.
	var flipped := _flipped(resting)
	world.present(flipped, false)
	_check(world.drift_following() == "pipsport", tag + "Flipping the wheel starts the camera following the pipsport")
	var item_x: float = (world._drift_point("pipsport") as Vector3).x
	_check(absf(item_x - pip_x) > 0.5, tag + "The item is away from the spirit (%.2f m), so the follow shows something" % absf(item_x - pip_x))
	_check(is_equal_approx(world._camera_center().x, clampf(item_x, -3.2, 12.0)), tag + "The camera aims at the item, not the spirit")
	# It runs until the item rests, long before the cap, then goes back.
	var seconds := 0.0
	for _frame in range(600):
		world._advance_camera(FRAME)
		world._advance_items(FRAME)
		seconds += FRAME
		if not world.drifting(): break
	_check(not world.drifting() and seconds > world.DRIFT_START_GRACE and seconds < world.DRIFT_FOLLOW, tag + "The follow ends when the item rests, after %.2f s (cap %.1f s)" % [seconds, world.DRIFT_FOLLOW])
	var rest: Vector3 = world._drift_point("pipsport")
	_check(absf(rest.x - (-1.6)) < 0.05 and absf(rest.z - 3.0) < 0.05, tag + "It rests on the landing")
	_check(is_equal_approx(world._camera_center().x, pip_x), tag + "The camera's aim is back on the spirit")
	for _frame in range(120): world._advance_camera(FRAME)
	_check(absf(world._follow_center.x - pip_x) < 0.05, tag + "The camera has eased back to the spirit (%.2f m off)" % absf(world._follow_center.x - pip_x))
	# An item that keeps moving is let go at the cap.
	world.present(resting, true)
	world.present(flipped, false)
	var held := _cap_run(world)
	_check(held >= world.DRIFT_FOLLOW - FRAME and held <= world.DRIFT_FOLLOW + FRAME, tag + "An item that never rests is followed for %.2f s, the cap" % held)
	# Not followed: the stage finished, or the item shows no body.
	world.present(resting, true)
	world._completion_view = true
	_check(not world.follow_drift("pipsport"), tag + "A finished stage follows nothing")
	world._completion_view = false
	_check(not world.follow_drift("no-such-item"), tag + "An item with no body follows nothing")
	# Live beside a friend's memory: only a tick the live spirit acted on follows.
	world.present(resting, true)
	world.drift_own_only = true
	world.present(flipped, false)
	_check(not world.drifting(), tag + "A flip the live spirit did not make (the memory's) never moves the camera")
	world.present(resting, true)
	world.drift_own_tick = true
	world.present(flipped, false)
	_check(world.drift_following() == "pipsport", tag + "The live spirit's own flip does")
	world.end_drift()
	world.present(flipped, false)
	_check(not world.drifting(), tag + "The same tick shown again (the wake's re-present) follows nothing")
	world.drift_own_only = false
	world.drift_own_tick = false
	# Hand control back at once.
	world.present(resting, true)
	world.present(flipped, false)
	_check(world.drifting(), tag + "A second flip follows again")
	world.end_drift()
	_check(not world.drifting() and is_equal_approx(world._camera_center().x, pip_x), tag + "Handing control back puts the camera's aim on the spirit")
	world.queue_free()
	await process_frame

## Follows an item that never settles (moved 0.5 m a frame) and returns how
## long the follow ran.
func _cap_run(world: Node3D) -> float:
	var seconds := 0.0
	var piece: RefCounted = world._item_pieces.pipsport
	for frame in range(600):
		piece.root.position = Vector3(float(frame) * 0.5, 0, 0)
		world._advance_drift(FRAME)
		seconds += FRAME
		if not world.drifting(): break
	return seconds

## The screen's side: a fresh touch, click or key ends the follow, a stick that
## starts moving does, and the tap or hold that flipped the wheel does not.
func _input_hand_back() -> void:
	var screen := Preview.new()
	var world := _FakeWorld.new()
	screen.world = world
	screen.stick = Joystick.new()
	var press := InputEventScreenTouch.new()
	press.pressed = true
	world.following = true
	screen._input(press)
	_check(not world.following, "A tap hands the camera back")
	var release := InputEventScreenTouch.new()
	release.pressed = false
	world.following = true
	screen._input(release)
	_check(world.following, "Letting go of the tap that flipped the wheel does not")
	var key := InputEventKey.new()
	key.pressed = true
	key.echo = true
	screen._input(key)
	_check(world.following, "A key held through the drift repeating does not")
	key.echo = false
	screen._input(key)
	_check(not world.following, "A new key press hands it back")
	var click := InputEventMouseButton.new()
	click.pressed = true
	world.following = true
	screen._input(click)
	_check(not world.following, "A click hands it back")
	# The stick: held through the flip it keeps the follow, a fresh move ends it.
	screen.stick.value = Vector2(1, 0)
	screen._note_stick()
	world.following = true
	screen._note_stick()
	_check(world.following, "A stick already held when the drift began does not end it")
	screen.stick.value = Vector2.ZERO
	screen._note_stick()
	screen.stick.value = Vector2(0, 1)
	screen._note_stick()
	_check(not world.following, "A stick that starts moving hands the camera back")
	screen.stick.free()
	screen.free()

## Stands in for the world: only what the screen's hand-back calls.
class _FakeWorld extends Node3D:
	var following := false
	func end_drift() -> void: following = false

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL: " + message)
