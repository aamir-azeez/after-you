extends SceneTree
## The stage bar over every replay (presentation/replay_deck.gd), and a saved run on the
## chapter screen: going to a stage, the runs before it, and back (presentation/run_replay_flow.gd).
const Canonical = preload("res://core/v2/canonical.gd")
const Chain = preload("res://tests/chapter_chain.gd")
const Shelf = preload("res://presentation/chapter_thumbnail_shelf.gd")
const Controls = preload("res://presentation/chapter_controls.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Registry = preload("res://services/chapter_registry.gd")
const ReplayDeck = preload("res://presentation/replay_deck.gd")
const ReplayRun = preload("res://services/replay_run.gd")
const RunReplayFlow = preload("res://presentation/run_replay_flow.gd")
const SIZE := Vector2i(1280, 720)

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await _bar()
	await _screen()
	print("REPLAY DECK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _view() -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = SIZE
	viewport.handle_input_locally = true
	root.add_child(viewport)
	return viewport

func _bar() -> void:
	var viewport := _view()
	# A shared replay plays over Main, whose picture shelf loads nothing meanwhile.
	var shelf := Shelf.new()
	shelf.playing = func() -> bool: return true
	viewport.add_child(shelf)
	var controls := Controls.new()
	controls.settings = {"reduced_motion": true}
	viewport.add_child(controls)
	controls.hud.visible = true
	controls.overlay.visible = false
	var deck: ReplayDeck = ReplayDeck.attach(controls)
	# Its clock is moved by hand below.
	deck.set_process(false)
	var chosen: Array = []
	deck.stage_chosen.connect(func(stage: int) -> void: chosen.append(stage))
	_check(not deck.visible, "Nothing shows until a replay is on screen")
	deck.show_run(Registry.LIGHTHOUSE, range(6))
	deck.mark(2)
	deck.set_on(true)
	deck.set_process(false)
	await _frames(3)
	_check(range(6).all(func(stage: int) -> bool: return (deck.strip.tile(stage).find_child("Art", true, false) as TextureRect).texture != null), "Every stage is pictured while the shelf rests")
	for stage in range(6):
		var named := deck.strip.tile(stage).find_child("Name", true, false) as Label
		_check(named.get_visible_line_count() == named.get_line_count(), "Stage %d's whole name is drawn: %d of %d lines in %s, line %d, min %s" % [stage, named.get_visible_line_count(), named.get_line_count(), named.size, named.get_line_height(), named.get_minimum_size()])
	_check(deck.bar.visible and deck.strip.stages() == range(6) and deck.strip.marked() == 2 and not deck.tucked(), "A replay shows its stages with the one playing picked out")
	_check(Rect2(Vector2.ZERO, controls.hud.size).encloses(deck.bar.get_global_rect()), "The bar is on screen: %s" % deck.bar.get_global_rect())
	_check(not deck.bar.get_global_rect().intersects(controls.fast_forward_button.get_global_rect()), "and clear of Fast-forward")
	_check(controls.hint_label.modulate.a == 0.0, "The hint line gives way to it")
	deck._process(ReplayDeck.IDLE_SECONDS - 0.1)
	_check(not deck.tucked(), "It stays a while without a touch")
	deck._process(0.2)
	_check(deck.tucked() and not deck.bar.visible and controls.hint_label.modulate.a == 1.0, "then tucks itself away, and the hint is back")
	# The touch that brings it back lands on a stage: it presses nothing.
	var at: Vector2 = deck.strip.tile(3).get_global_rect().get_center()
	_touch(viewport, at, true)
	_check(not deck.tucked() and deck.bar.visible and not deck.open_to_taps(), "Any touch brings it back")
	_touch(viewport, at, false)
	await _frames(2)
	deck._process(0.0)
	deck._process(0.0)
	_check(chosen.is_empty() and deck.open_to_taps(), "and that touch presses nothing: " + str(chosen))
	_touch(viewport, at, true)
	deck._process(ReplayDeck.IDLE_SECONDS * 2.0)
	_check(not deck.tucked(), "A finger resting on it keeps it")
	_touch(viewport, at, false)
	_check(deck.strip.marked() == 3 and chosen.is_empty(), "A tap picks the stage out at once")
	deck._process(0.0)
	_check(chosen.is_empty(), "Before anything is built the tap is drawn")
	deck._process(0.0)
	_check(chosen == [3], "then the replay goes there, once: " + str(chosen))
	deck.set_waiting(true)
	deck._process(ReplayDeck.WAIT_SECONDS * 0.5)
	_check(not deck.wait_bar.visible, "A short wait shows nothing")
	deck._process(ReplayDeck.WAIT_SECONDS)
	_check(deck.wait_bar.visible, "A longer one shows the bar")
	deck.set_waiting(false)
	_check(not deck.wait_bar.visible, "until it is over")
	_check(not deck.older_button.visible, "No Older runs until there are some")
	deck.offer_older(true)
	await _frames(2)
	_check(deck.older_button.is_visible_in_tree() and not deck.older_button.get_global_rect().intersects(controls.pause_button.get_global_rect()), "Older runs sits beside Pause")
	deck.show_run(Registry.LIGHTHOUSE, [4])
	_check(not deck.bar.visible, "One stage alone needs no bar")
	deck.show_run(Registry.LIGHTHOUSE, [0, 1])
	deck.set_on(false)
	_check(not deck.visible and controls.hint_label.modulate.a == 1.0, "The bar goes with the replay")
	# Left-handed: the sides swap.
	controls.settings["left_handed"] = true
	deck.set_on(true)
	deck._place()
	_check(is_equal_approx(deck.bar.position.x + deck.bar.size.x * 0.5, ReplayDeck.BUTTON_SIDE + (deck.size.x - ReplayDeck.STICK_SIDE - ReplayDeck.BUTTON_SIDE) * 0.5), "Left-handed, it keeps to the middle of its own room")
	viewport.queue_free()
	await process_frame

## A finished run on the level's own page.
func _screen() -> void:
	var viewport := _view()
	var key := Registry.RELAY
	var chain := Chain.read(key)
	var game: Node = load(Registry.solo_scene(key)).instantiate()
	game.chapter_key = key
	game.settings = {"sound": false, "haptics": false, "reduced_motion": true, "assistance": true, "photo_prompts": false, "left_handed": false}
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	var guard := 0
	while game.building() and guard < 2000:
		guard += 1
		await process_frame
	var pairs: Array = chain.pairs.map(func(pair: Dictionary) -> Dictionary:
		return {"a": pair.a, "b": pair.b, "passes": pair.turns.slice(1, pair.turns.size() - 1)} if pair.turns.size() > 2 else {"a": pair.a, "b": pair.b})
	var flow: RefCounted = game.run_replays
	game._watch_local_pairs(pairs)
	_check(game.mode == "replay" and game.replay_pair_index == 0 and flow.deck.visible and flow.deck.strip.stages() == [0, 1], "A run plays from its first stage under its stage bar")
	flow._chose(1)
	guard = 0
	while game.replay_pair_index == 0 and guard < 4000:
		flow.service()
		guard += 1
		await process_frame
	_check(game.replay_pair_index == 1 and game.mode == "replay" and Canonical.same(game.checkpoint, chain.checkpoints[1]) and flow.deck.strip.marked() == 1, "A tapped stage plays from where the one before it ended")
	flow._chose(0)
	_check(game.replay_pair_index == 0 and game.replay_cursor == 0 and Canonical.same(game.checkpoint, chain.checkpoints[0]), "Going back plays the first stage from its start, with no wait")
	# A stage that runs out while another is asked for does not play on past it.
	flow.go_to(1, true)
	_check(game.replay_pair_index == 1, "A stage already worked out follows at once")
	game._pause()
	_check(game.mode == "paused" and not flow.deck.is_visible_in_tree(), "The pause card covers no bar")
	flow._chose(0)
	_check(game.replay_pair_index == 1, "and nothing jumps under it")
	game._resume_replay()
	_check(game.mode == "replay" and flow.deck.is_visible_in_tree(), "Resume brings it back")
	# Older runs.
	var row := func(index: int) -> Dictionary: return {"stage_index": index, "pair": pairs[index]}
	flow._older = [ReplayRun.of(key, pairs.slice(0, 1), {"attempt": 1, "rows": [row.call(0)], "playback_rows": [row.call(0)], "current": false})]
	flow.open_older()
	_check(game.mode == RunReplayFlow.MODE and _titles(game) == ["Attempt 1"], "Older runs lists the run before: %s" % [_titles(game)])
	game._retry_cancel.call()
	_check(game.mode == "replay" and game.running and game.replay_pair_index == 1, "Back returns to the replay where it was")
	flow.open_older()
	(game.overlay.find_child("RunTitle", true, false) as Button).pressed.emit()
	_check(game.mode == "replay" and game.replay_pair_index == 0 and not flow.deck.bar.visible, "Its card plays it, and one stage has no bar")
	# With a stage removed from Replays, the ones after it still play from what it left.
	game._watch_local_pairs(pairs, [0] as Array[int])
	_check(game.replay_pair_index == 1 and flow.deck.strip.stages() == [1] and Canonical.same(game.checkpoint, chain.checkpoints[1]), "A removed stage is passed over and not pictured")
	# The last turn played back and a turn's preview stay plain.
	game.mode = "watch"
	flow.sync()
	_check(not flow.deck.visible, "The last turn played back has no stage bar")
	game._leaving = true
	viewport.queue_free()
	await process_frame

func _titles(game: Node) -> Array:
	return game.overlay.find_children("RunTitle", "Button", true, false).filter(func(title: Button) -> bool: return title.is_visible_in_tree()).map(func(title: Button) -> String: return title.text)

func _touch(viewport: Viewport, at: Vector2, pressed: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.position = at
	mouse.global_position = at
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	mouse.pressed = pressed
	viewport.push_input(mouse, true)

func _frames(count: int) -> void:
	for _frame in range(count): await process_frame

func _check(okay: bool, message: String) -> void:
	checks += 1
	if okay: return
	failures += 1
	push_error(message)
