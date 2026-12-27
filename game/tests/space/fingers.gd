extends "res://tests/space/play.gd"
## Plays a space level's ROUTE by hand: the same steps as play.gd, but every tick is a thumb on the real play screen's
## stick and a second finger on its Jump and action buttons, through the engine's own touch input, then one physics tick
## of the game (relay_preview.gd). take_turn() also taps the cards between turns.
const TICK := 1.0 / 30.0
const THUMB := 0
const FINGER := 1
## Cards are waited for by frames, a minute's worth at most.
const LONGEST_WAIT := 3600

var game: Node
var _thumb_down := false

func _touch(finger: int, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = down
	_send(event)

static func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()

## Where a point of `control` is on the window's glass.
static func _on_glass(control: Control, at: Vector2) -> Vector2:
	return control.get_viewport().get_final_transform() * control.get_global_transform_with_canvas() * at

func tap(button: Control) -> void:
	var at := _on_glass(button, button.size * 0.5)
	_touch(FINGER, at, true)
	_touch(FINGER, at, false)

## `way` of the floor (x, z) with the thumb; nothing lifts it.
func _steer(way: Vector2) -> void:
	var stick: Control = game.stick
	if way == Vector2.ZERO:
		if _thumb_down: _touch(THUMB, _on_glass(stick, stick.size * 0.5), false)
		_thumb_down = false
		return
	if not _thumb_down: _touch(THUMB, _on_glass(stick, stick.size * 0.5), true)
	_thumb_down = true
	var right: Vector3 = game.world.camera.global_basis.x
	var forward: Vector3 = game.world.camera.global_basis.z
	var drag := InputEventScreenDrag.new()
	drag.index = THUMB
	drag.position = _on_glass(stick, stick.size * 0.5 + Vector2(way.dot(Vector2(right.x, right.z).normalized()), way.dot(Vector2(forward.x, forward.z).normalized())) * float(stick.MAX_TRAVEL))
	_send(drag)

func give(input: Dictionary) -> void:
	_steer(Vector2(float(input.get("move_x", 0.0)), float(input.get("move_z", 0.0))))
	if input.has("jump"): tap(game.controls.jump_button)
	if input.get("interact", false): tap(game.action_button)
	tick()

func tick() -> void:
	game._physics_process(TICK)
	game.world._process(TICK)

## The next turn from the card on screen to the card after it: taps it open, sits through the friend's replay, plays
## `list`, and taps Finish and Save. Why it could not, or "".
func take_turn(list: Array, last: bool) -> String:
	if not await _cards(["play"]): return "the turn never started: %s" % game.mode
	sim = game.sim
	var problem := follow(list)
	_steer(Vector2.ZERO)
	if not problem.is_empty(): return problem
	for _tick in range(int(sim.duration_limit())):
		if game.mode != "play": break
		if not last and game.finish_button.visible and not game.finish_button.disabled: tap(game.finish_button)
		tick()
	if bool(sim.complete) != last: return "the stage %s, at tick %d in %s" % ["never finished" if last else "finished early", int(sim.tick), game.mode]
	if not await _cards(["ready", "complete"]): return "the turn was never saved: %s (%s)" % [game.mode, game.journey.last_error]
	return ""

## Taps what a card offers to go on until the game is in one of `modes`.
func _cards(modes: Array) -> bool:
	var tree := game.get_tree()
	for _frame in range(LONGEST_WAIT):
		if game.mode in modes and not game._glancing: return true
		if game.mode in ["watch", "play"]: tick()
		elif game.ending_flow.playing(): game.ending_flow._player.advance(TICK)
		var button := _way_on()
		if button != null: tap(button)
		await tree.process_frame
	return false

func _way_on() -> Button:
	if game.mode in ["ready", "review"]:
		for button: Button in game.overlay.find_children("*", "Button", true, false):
			if button.is_visible_in_tree() and not button.disabled and (button in game._ready_turn_buttons.values() or button.get_meta("action_id", "") == "save"): return button
	return null
