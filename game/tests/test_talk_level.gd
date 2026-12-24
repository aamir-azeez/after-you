extends SceneTree
## Talks in a real level (presentation/level_talk.gd on relay_preview.gd), with the placeholder words of tests/fixtures/talk:
## First Steps played from its opening talk to its closing one. A talk that holds the level takes no tick of the turn, a bubble
## holds nothing, each is heard once, a pause holds it, leaving plays it from the top, and a replay shows a turn's own bubbles.
const Preview = preload("res://relay_preview.gd")
const Journey = preload("res://services/relay_journey.gd")
const Registry = preload("res://services/chapter_registry.gd")
const LevelTalk = preload("res://presentation/level_talk.gd")
const TalkScript = preload("res://services/talk_script.gd")
const Witness = preload("res://tests/first_steps_v2_witness.gd")
const KEY := "first-steps@2"
var checks := 0
var failures := 0
var directory := "user://talk-level-%s" % Crypto.new().generate_random_bytes(8).hex_encode()

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1600, 720)
	DirAccess.make_dir_recursive_absolute(directory)
	LevelTalk.forced = true
	TalkScript.folder = "res://tests/fixtures/talk/"
	await _left_and_paused()
	await _played()
	TalkScript.folder = TalkScript.FOLDER
	LevelTalk.forced = false
	await _quiet()
	await _lets_go()
	for filename: String in DirAccess.get_files_at(directory): DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	print("TALK LEVEL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _open(name: String) -> Node:
	var screen: Node = Preview.new()
	screen.chapter_key = KEY
	screen.journey = Journey.new(directory.path_join(name + ".json"), null, KEY)
	screen.settings = {"haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false}
	screen.level_talk.run.seen.path = directory.path_join(name + "-seen.json")
	screen.level_talk.notes.path = directory.path_join(name + "-notes.json")
	root.add_child(screen)
	screen.set_physics_process(false)
	screen.set_process(false)
	for _frame in 600:
		if screen.mode != "loading": break
		await process_frame
		screen._poll_journal_load()
	return screen

func _close(screen: Node) -> void:
	root.remove_child(screen)
	screen.free()
	await process_frame

## The talk's own clock, by hand, until `until` holds.
func _run_until(screen: Node, until: Callable, tap := true) -> void:
	for _step in 4000:
		if until.call(): return
		var talk: RefCounted = screen.level_talk
		if talk.view != null:
			if talk.view._out and not talk.run.replies().is_empty():
				var row: Array = (talk.view.moment if talk.view.moment.shown() else talk.view.panel).answers.buttons()
				if not row.is_empty(): (row[0] as Button).pressed.emit()
			elif tap: _tap(talk.view)
			if talk.view != null: talk.view._process(0.1)
		if is_instance_valid(talk.shot): talk.shot._process(0.1)
	_check(false, "The talk goes on")

func _tap(view: Control) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	view._gui_input(press)

func _left_and_paused() -> void:
	var screen: Node = await _open("left")
	var talk: RefCounted = screen.level_talk
	_check(talk.talking() and screen.mode == LevelTalk.MODE and not screen.overlay.visible and not screen.running, "The level opens with its talk instead of a card")
	_check(screen.world.talkers.has("elder"), "The talk's own character stands in the level")
	var first := str(talk.run.line().id)
	talk.view._process(0.4)
	talk.view._process(0.3)
	var some: int = talk.view.panel.words.visible_characters
	_check(some > 0 and some < talk.view.panel.words.text.length(), "The letters come up one after another (%d)" % some)
	_tap(talk.view)
	_check(talk.view.panel.words.visible_characters == -1 and str(talk.run.line().id) == first, "A tap shows the rest of them")
	_tap(talk.view)
	_same(talk.run.line().id, "open.0.2", "The next goes on")
	await _close(screen)
	screen = await _open("left")
	talk = screen.level_talk
	_same([talk.talking(), talk.run.line().id], [true, first], "Left in the middle, it plays from the top")
	_seats(talk)
	_tap(talk.view)
	_tap(talk.view)
	var held := str(talk.run.line().id)
	screen._pause()
	_check(screen.mode == "paused" and screen.overlay.visible and not talk.view.visible, "A talk can be paused")
	_tap(talk.view)
	_same(talk.run.line().id, held, "and waits there")
	talk.resume()
	_same([screen.mode, talk.run.line().id, talk.view.visible], [LevelTalk.MODE, held, true], "Resume goes on from the same line")
	(talk.view.get_node("TalkSkip") as Button).pressed.emit()
	_check(not talk.run.running and not talk.run.due("first-steps:open"), "Skip ends all of it at once")
	await _run_until(screen, func() -> bool: return talk.view == null, false)
	_same([screen.mode, screen.running, int(screen.sim.tick)], ["play", true, 0], "and the turn starts, none of its time gone")
	await _close(screen)
	screen = await _open("left")
	_same(screen.mode, "ready", "A skipped talk stays skipped")
	await _close(screen)

## Whoever holds the phone is "orange" and gets the answers, in the blue pip too, unless a picture says which pip it was.
func _seats(talk: RefCounted) -> void:
	var asked := func() -> Array: return talk._spoken(talk.cues.talk("open")).filter(func(line: Dictionary) -> bool: return line.has("replies")).map(func(line: Dictionary) -> String: return str(line.by))
	_same([talk.who("orange"), talk.who("blue"), asked.call()], ["p0", "p1", ["orange"]], "The orange pip's player is orange")
	talk._me = "p1"
	_same([talk.who("orange"), talk.who("blue"), asked.call()], ["p1", "p0", ["orange"]], "The blue pip's player has the same answers to give")
	talk._fixed = true
	_same([talk.who("orange"), talk.who("blue"), asked.call()], ["p0", "p1", ["blue"]], "In a fixed talk each pip is the one in the picture")
	talk._me = "p0"
	talk._fixed = false

func _played() -> void:
	var evidence: Dictionary = Witness.new().chapter()
	_check(str(evidence.error).is_empty(), "The level plays through: %s" % evidence.error)
	if not str(evidence.error).is_empty(): return
	var screen: Node = await _open("played")
	var talk: RefCounted = screen.level_talk
	var said: Array = []
	talk.line_due.connect(func(line: Dictionary) -> void: said.append(str(line.id)))
	var free := func() -> bool: return talk.view == null
	await _run_until(screen, free)
	_same(screen.mode, "play", "The talk over, the first turn is on")
	_check("open.2.0.0" in said and "open.2.1" not in said, "The answer picked is the one that is followed: %s" % [said])
	var hashes: Array[String] = []
	for pair: Dictionary in evidence.pairs:
		for recorded: Dictionary in pair.turns:
			if screen.mode == "ready": screen._begin()
			for _tick in 4000:
				if screen.mode == LevelTalk.MODE: await _run_until(screen, free)
				if screen.mode != "watch": break
				screen.advance_input({"move_x": 0.0, "move_z": 0.0, "interact": false})
			_check(screen.mode == "play", "The turn starts (%s)" % screen.mode)
			for frame: Dictionary in Registry.simulation_script(KEY).expand_recording_inputs(recorded):
				if screen.mode != "play": break
				var before: int = Journey.tick_of(screen.sim)
				screen.advance_input(frame)
				talk.bubbles.advance(1.0 / 30.0)
				if Journey.tick_of(screen.sim) != before + 1 and screen.mode == "play": _check(false, "A tick was held back by a bubble")
			if screen.mode == "play": screen._finish()
			for _frame in 900:
				if screen.mode in ["review", "complete", "ready", LevelTalk.MODE]: break
				screen._process(0.1)
				await process_frame
			if screen.mode == "review":
				_same(str(screen.review.recording_hash), str(recorded.recording_hash), "Talking changes nothing in the recording")
				hashes.append(str(screen.review.recording_hash))
				screen._accept()
			for _frame in 60:
				if screen.mode != "review": break
				await process_frame
			if screen.mode == LevelTalk.MODE: await _run_until(screen, free)
	for _frame in 3000:
		if not screen.ending_flow.playing(): break
		screen.ending_flow._player.advance(1.0 / 30.0)
	_check(screen.journey.chapter_complete(), "Played to its end (%s)" % screen.mode)
	await _run_until(screen, free)
	_check(screen.mode == "complete" and screen.overlay.visible, "The end card follows the closing talk (%s)" % screen.mode)
	for id: String in ["first_near_the_plate.0", "first_near_the_plate.1", "stage_done:a-little-lift.0", "turn:a-place-to-grow.0", "item_taken:seed.0", "done.1"]: _same(said.count(id), 1, "%s is said once: %s" % [id, said])
	var noted := hashes.filter(func(recording: String) -> bool: return not talk.notes.of(recording).is_empty())
	_check(noted.size() >= 2, "The turns that were talked over have a note (%d)" % noted.size())
	var first: Dictionary = talk.notes.of(noted[0])
	_same([first.said[0][1], first.tempers.p0, first.tempers.p1], ["first_near_the_plate", "cheery", "curious"], "with how each pip talks")
	said.clear()
	talk.replaying({"recording_hash": noted[0]})
	talk.replay_step(int(first.said[0][0]) - 1)
	_same(said, [], "A replay is quiet until then")
	talk.replay_step(int(first.said[0][0]))
	_same(said, ["first_near_the_plate.0", "first_near_the_plate.1"], "and says them on their tick")
	talk.clear()
	said.clear()
	talk.replaying({"recording_hash": "0".repeat(64)})
	talk.replay_step(9999)
	_same(said, [], "An old recording plays as it always did")
	talk.tell("done", Callable())
	_check(talk.talking() and screen.mode == LevelTalk.MODE, "Asked for, a talk plays again")
	await _run_until(screen, free)
	_same(screen.mode, "complete", "and hands the screen back")
	await _close(screen)

## Off, a level is what it was.
func _quiet() -> void:
	var screen: Node = await _open("quiet")
	_check(screen.mode == "ready" and not screen.level_talk.cues.active() and screen.world.talkers.is_empty(), "With talks off the level opens on its card")
	await _close(screen)

## A closed level takes its talk with it, with talks off (every level has one) and with one still going.
func _lets_go() -> void:
	for on: bool in [false, true]:
		LevelTalk.forced = on
		TalkScript.folder = "res://tests/fixtures/talk/" if on else TalkScript.FOLDER
		var screen: Node = await _open("let-go-%s" % on)
		_same(screen.level_talk.talking(), on, "Talks on: %s" % on)
		var kept: Array = [screen.level_talk, screen.level_talk.cues, screen.level_talk.run, screen.level_talk.notes, screen.level_talk.bubbles].map(func(each: RefCounted) -> WeakRef: return weakref(each))
		await _close(screen)
		await process_frame
		_same(kept.map(func(each: WeakRef) -> bool: return each.get_ref() == null), [true, true, true, true, true], "Nothing of the talk is left behind")
	TalkScript.folder = TalkScript.FOLDER
	LevelTalk.forced = false

func _same(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s: %s, not %s" % [label, actual, expected])

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
