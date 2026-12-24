extends SceneTree
## Talking characters in a level (presentation/level_talk.gd, services/talk_cues.gd): the cues by themselves, then every
## chapter with a "talk" played through its own solo screen, start to end card. Each line speaks once, in its order; a bubble
## never pauses the turn or takes a touch; the name hook goes on without a name; Skip leaves at once.
const Preview = preload("res://relay_preview.gd")
const Journey = preload("res://services/relay_journey.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")
const TalkCues = preload("res://services/talk_cues.gd")
const TalkRun = preload("res://services/talk_run.gd")
const LevelTalk = preload("res://presentation/level_talk.gd")
const Witness = preload("res://tests/chapter_witness.gd")
var checks := 0
var failures := 0
var directory := ""
var _licks := 0
var _elder := Vector3.ZERO

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	directory = "user://level-talk-%s" % Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_recursive_absolute(directory)
	_cues()
	_runs()
	_script()
	for key: String in Index.keys():
		if Index.data(key).talk.is_empty(): continue
		_words(key)
		await _played(key)
		await _skipped(key)
	for filename: String in DirAccess.get_files_at(directory): DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	print("LEVEL TALK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _state(more: Dictionary = {}) -> Dictionary:
	var state := {"stage_id": "one", "turn_number": 1, "active_slot": "p0", "players": {"p0": {"x": 0, "z": 0}}, "events": [], "hold_pads": {"plate": false},
		"context_action": {"id": "", "enabled": false}, "mechanisms": {"items": {"ball": {"spot": ""}}}}
	state.merge(more, true)
	return state

func _cues() -> void:
	var cues := TalkCues.new()
	var said: Array = []
	cues.line_due.connect(func(line: Dictionary) -> void: said.append(line.id))
	var hi := {"id": "hi", "on": "turn", "turn": 1, "text": "Hi {name}", "text_without_name": "Hi"}
	cues.setup([hi, {"id": "walk", "on": "still", "after": 1.0, "before": "walked"}, {"id": "stuck", "on": "still", "after": 2.0},
		{"id": "plate", "on": "pad:plate"}, {"id": "throw", "on": "action:throw"}, {"id": "rest", "on": "rests:shelf"},
		{"id": "other", "on": "turn", "stage": "two"}, {"id": "hold", "on": "still", "after": 0.0, "while": "action:take"}, {"id": "bye", "on": "done"}])
	cues.turn_began(_state())
	for _tick in range(29): cues.step(_state())
	_same(said, ["hi"], "The first turn's line speaks as it starts, and nothing hurries a player who just arrived")
	for _tick in range(3): cues.step(_state())
	_same(said, ["hi", "walk"], "A player who has not moved for a second is told how")
	cues.step(_state({"players": {"p0": {"x": 8, "z": 0}}}))
	for _tick in range(62): cues.step(_state({"players": {"p0": {"x": 8, "z": 0}}}))
	_same(said, ["hi", "walk", "stuck"], "Standing still later counts from the last step")
	cues.step(_state({"hold_pads": {"plate": true}, "context_action": {"id": "throw", "enabled": true}, "mechanisms": {"items": {"ball": {"spot": "shelf"}}}}))
	_same(said.slice(3), ["plate", "rest", "throw"], "A pad, an item set down and an action on offer each speak")
	cues.step(_state({"context_action": {"id": "take", "enabled": true}}))
	cues.turn_began(_state({"stage_id": "two"}))
	_same(said.slice(6), ["hold", "other"], "A line can wait for an action, and a stage's own line for its stage")
	cues.turn_began(_state())
	_same(said.count("hi"), 1, "No line speaks twice")
	_same(cues.talk("done").map(func(line: Dictionary) -> String: return line.id), ["bye"], "A full talk is its moment's lines")
	var over := TalkCues.new()
	var spoke: Array = []
	over.line_due.connect(func(line: Dictionary) -> void: spoke.append(line.id))
	over.setup([{"id": "over", "on": "floor:far"}])
	over.turn_began(_state())
	for floor: String in ["near", "near", "far", "far", "near", "far"]: over.step(_state({"players": {"p0": {"x": 0, "z": 0, "surface_id": floor}}}))
	_same(spoke, ["over"], "Coming onto a floor from another speaks once")
	var paged: Array = TalkCues.pages([{"id": "a", "on": "open", "hook": "ask", "needs_answer": true, "text": ["1 {name}", "2"], "text_without_name": ["1", "2"], "replies": [{"text": "x", "then": [{"id": "r", "text": ["3", "4"]}]}]},
		{"id": "b", "on": "turn", "text": ["5", "6"], "then": [{"id": "c", "text": "7"}]}])
	_same(paged.map(func(line: Dictionary) -> String: return line.id), ["a", "a.2", "b"], "Every page of a full talk is a line of its own")
	_check(paged[0].has("hook") and not paged[0].has("replies") and paged[0].text_without_name == "1" and not paged[1].has("hook") and paged[1].replies[0].then.size() == 2, "The first page keeps the hook and the last the replies")
	_same(paged[2].then.map(func(line: Dictionary) -> String: return line.text), ["6", "7"], "In play the other pages and the answers follow the cue")
	_same(TalkCues.words(hi, "Sam"), "Hi Sam", "A line can use the player's name")
	_same(TalkCues.words(hi, ""), "Hi", "Without a name the line has its own words")

func _run_of() -> TalkRun:
	var run := TalkRun.new()
	run.seen.path = directory.path_join("seen.json")
	return run

func _runs() -> void:
	var lines := [{"id": "a", "text": "A"}, {"id": "q", "text": "Q", "replies": [{"text": "1", "then": [{"id": "deep", "text": "D", "replies": [{"text": "x"}, {"text": "y"}]}]},
		{"text": "2"}, {"text": "3"}, {"text": "4", "does": "leave", "then": [{"id": "bye", "text": "B"}]}]}, {"id": "name", "hook": "ask", "needs_answer": true, "text": "N"}, {"id": "z", "text": "Z"}]
	var run := _run_of()
	var up: Array = []
	var over: Array = []
	var asked: Array = []
	run.line_up.connect(func(line: Dictionary, _replies: Array) -> void: up.append(line.id))
	run.ended.connect(func(leaves: bool, answers: Dictionary) -> void: over.append([leaves, answers]))
	run.hook_due.connect(func(hook: String) -> void: asked.append(hook))
	run.start("t", lines)
	run.go_on()
	run.go_on()
	_same(up, ["a", "q"], "A tap goes on, and never past a question")
	run.pause()
	run.reply(0)
	run.go_on()
	_same(up, ["a", "q"], "A pause holds the talk")
	run.resume()
	_same(up, ["a", "q", "q"], "Going on shows the same line again")
	run.reply(0)
	run.abandon()
	_check(run.due("t") and over.is_empty() and not FileAccess.file_exists(run.seen.path), "Left in the middle: not seen, nothing written")
	up.clear()
	run.start("t", lines)
	run.go_on()
	run.reply(3)
	_same(up, ["a", "q", "bye"], "It plays again from the top, and a reply's own lines follow it")
	run.go_on()
	_same(over, [[true, {"q": 3}]], "The leaving reply leaves once its line is over, and the unfinished talk's answers are forgotten")
	_check(run.due("t"), "Leaving by a reply keeps the talk for next time")
	up.clear()
	over.clear()
	run.start("t", lines)
	run.go_on()
	run.reply(0)
	run.reply(1)
	run.pause()
	run.hook_answered("")
	_same([asked, up], [["ask"], ["a", "q", "deep"]], "A hook is asked for before its line, and a pause holds its answer's line")
	run.resume()
	_same(up, ["a", "q", "deep", "z"], "With no answer, the line about it is left out")
	run.go_on()
	_same(over, [[false, {"q": 0, "deep": 1}]], "A talk ends with its answers")
	_check(not run.due("t") and not _run_of().due("t"), "Ended is seen, on this phone too")
	run.start("s", lines)
	run.skip()
	_check(not run.due("s") and over.size() == 2 and not run.running, "Skipped is seen")

## What a cue says about one line or answer stays there, a scene may be a part of a longer talk, and one with no words may point.
func _script() -> void:
	var elder := {"speaker": "elder", "place": "panel", "text": ["One", "Two"]}
	var made: Array = TalkCues.of({"scenes": [{"trigger": "hello", "lines": [elder, elder, {"choice": "orange", "options": [{"text": "Stay"}, {"text": "Go"}]}]},
		{"trigger": "then", "lines": [elder]}, {"trigger": "stood", "lines": []}, {"trigger": "nothing", "lines": []}],
		"cues": {"hello": {"on": "open", "talk": "open", "hook": "ask", "hook_at": 1, "needs_answer": true, "leaves": "Go"}, "then": {"on": "open", "talk": "open"},
		"stood": {"on": "still", "after": 0.0, "while": "pad:plate", "points": "finish"}}})
	_same(made.map(func(line: Dictionary) -> bool: return line.has("hook") and line.has("needs_answer")), [false, true, false, false], "One line asks")
	_same(made[1].replies.map(func(reply: Dictionary) -> String: return str(reply.get("does", ""))), ["", "leave"], "One answer leaves")
	var cues := TalkCues.new()
	cues.setup(made)
	_same([cues.held("open"), cues.talk("open").size()], [["open"], 3], "Two scenes are one talk")
	var pointed: Array = []
	cues.line_due.connect(func(line: Dictionary) -> void: pointed.append(line.points))
	cues.turn_began(_state())
	cues.step(_state())
	_same(pointed, [], "It waits for the pad")
	cues.story_only = true
	cues.step(_state({"hold_pads": {"plate": true}}))
	_same(pointed, [], "A friend's turn being watched gets no hint")
	cues.story_only = false
	cues.step(_state({"hold_pads": {"plate": true}}))
	_same(pointed, ["finish"], "A pad held points")

func _words(key: String) -> void:
	var lines: Array = TalkCues.pages(TalkCues.read(Index.data(key).talk))
	var stages: Array = Registry.definition(key).stages.map(func(stage: Dictionary) -> String: return str(stage.id))
	var ids: Array = lines.map(func(line: Dictionary) -> String: return str(line.id))
	_check(not lines.is_empty() and ids.all(func(id: String) -> bool: return ids.count(id) == 1), "%s has a talk file, every id once" % key)
	for line: Dictionary in lines:
		_check(not line.has("stage") or line.stage in stages, "%s: %s names a stage of the level" % [key, line.id])
		_check(not line.has("hook") or LevelTalk.HOOKS.has(line.hook), "%s: %s asks for a known hook" % [key, line.id])
		_line_words(key, line, TalkCues.full(line))

func _line_words(key: String, line: Dictionary, full: bool) -> void:
	if line.get("variants") is Dictionary:
		var each := line.duplicate()
		each.erase("variants")
		for words: Variant in line.variants.values(): _line_words(key, each.merged({"text": "".join(words) if words is Array else words}, true), full)
		return
	var text := str(line.get("text", ""))
	if line.has("points"): _check(line.points in ["stick", "action", "finish"], "%s: a line points at a play control: %s" % [key, line])
	if line.has("points") and text.is_empty(): return
	if line.has("picture"):
		# One nobody draws is passed over.
		if not line.picture.kind.is_empty(): _check(full and str(line.picture.kind) == "film" and load("res://content/endings/%s.gd" % line.picture.look).DATA.film, "%s: a full talk shows a film there is: %s" % [key, line])
		return
	_check(not text.is_empty() and not str(line.get("speaker", "")).is_empty(), "%s: every line has words and a speaker: %s" % [key, line])
	_check(not text.contains("{") or text.count("{") == text.count("{name}") and not str(line.get("text_without_name", "")).is_empty(), "%s: a line with a name can be said without one: %s" % [key, text])
	if not line.has("replies"): return
	_check(full and line.replies.size() in [2, 3, 4], "%s: only a full talk asks, with 2 to 4 replies: %s" % [key, text])
	for reply: Dictionary in line.replies:
		_check(not str(reply.get("text", "")).is_empty() and str(reply.get("does", "")) in ["", TalkRun.LEAVE], "%s: every reply has words: %s" % [key, text])
		for then: Dictionary in reply.get("then", []): _line_words(key, then, true)

func _open(key: String, name: String) -> Node:
	var screen: Node = Preview.new()
	screen.chapter_key = key
	screen.journey = Journey.new(directory.path_join(name + ".json"), null, key)
	screen.settings = {"haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false}
	screen.level_talk.run.seen.path = directory.path_join(name + "-seen.json")
	screen.level_talk.notes.path = directory.path_join(name + "-notes.json")
	root.add_child(screen)
	screen.set_physics_process(false)
	screen.set_process(false)
	for _frame in range(600):
		if screen.mode != "loading": break
		await process_frame
		screen._poll_journal_load()
	return screen

func _close(screen: Node) -> void:
	root.remove_child(screen)
	screen.free()
	await process_frame

func _tap(screen: Node) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	screen.level_talk.view._gui_input(press)

## A line: one tap shows all of it, the next goes on.
func _read(screen: Node) -> void:
	_tap(screen)
	_tap(screen)

## A film in a talk: Elder's story goes on while blue licks the school bell, and nobody's tongue shows outside that.
func _watch_film(screen: Node) -> void:
	var film: Node = screen.ending_flow._player
	var blue: Node3D = screen.world.actors.p1
	var home := blue.position
	_check(screen.world.talkers.elder.position.is_equal_approx(_elder), "Elder tells it from where the ending left him")
	_licks += 1
	var shown := 0
	var rang := false
	for _frame in range(900):
		if not screen.ending_flow.playing(): break
		film.advance(1.0 / 30.0)
		if blue._tongue != null and blue._tongue.visible:
			shown += 1
			rang = rang or absf(screen.world.find_child("SchoolBell", true, false).rotation.z) > 0.02
		_check(screen.world.actors.p0._tongue == null, "Orange keeps its tongue in")
	await process_frame
	_check(shown > 10 and shown < 45 and rang, "Blue licks the bell and the bell moves (%d frames)" % shown)
	_check(not blue._tongue.visible and blue.position.is_equal_approx(home), "And stands where it stood, tongue away")
	_check(screen.mode == LevelTalk.MODE and screen.level_talk.talking() and "licked the bell" in str(screen.level_talk.run.line().text), "Elder asks about it next (%s)" % screen.level_talk.run.line())

## Taps a full talk through, taking the first reply of every question, with the talk's and the camera's clocks by hand.
func _talk_through(screen: Node) -> int:
	var talk: RefCounted = screen.level_talk
	var taps := 0
	for _step in 4000:
		if not talk.talking(): break
		if screen.ending_flow.playing():
			await _watch_film(screen)
			continue
		if talk.run.running:
			taps += 1
			if talk.view._out and not talk.run.replies().is_empty(): ((talk.view.moment if talk.view.moment.shown() else talk.view.panel).answers.buttons()[0] as Button).pressed.emit()
			else: _tap(screen)
		if talk.view != null: talk.view._process(0.1)
		if is_instance_valid(talk.shot) and talk.shot.is_processing(): talk.shot._process(0.1)
	return taps

func _played(key: String) -> void:
	var evidence: Dictionary = Witness.play(key, Witness.routes(key))
	_check(str(evidence.error).is_empty(), "%s plays through: %s" % [key, evidence.error])
	if not str(evidence.error).is_empty(): return
	var screen: Node = await _open(key, "played")
	var said: Array = []
	screen.level_talk.line_due.connect(func(line: Dictionary) -> void: said.append(line.get("id", "")))
	_check(screen.level_talk.talking() and not screen.overlay.visible, "%s opens with its talk instead of a card" % key)
	_check(await _talk_through(screen) >= 3 and screen.mode == "play", "%s: the talk over, the first turn is on, with no card between (%s)" % [key, screen.mode])
	for pair: Dictionary in evidence.pairs:
		for recorded: Dictionary in pair.turns:
			if screen.mode == "ready": screen._begin()
			for _tick in range(4000):
				if screen.mode != "watch": break
				screen.advance_input({"move_x": 0.0, "move_z": 0.0, "interact": false})
			_check(screen.mode == "play", "%s: the turn starts (%s)" % [key, screen.mode])
			for frame: Dictionary in Registry.simulation_script(key).expand_recording_inputs(recorded):
				if screen.mode != "play": break
				var before: int = Journey.tick_of(screen.sim)
				screen.advance_input(frame)
				screen.level_talk.bubbles.advance(1.0 / 30.0)
				if Journey.tick_of(screen.sim) != before + 1 and screen.mode == "play": _check(false, "%s: a tick was held back while someone spoke" % key)
			if screen.mode == "play": screen._finish()
			for _frame in range(900):
				if screen.mode in ["review", "complete", "ready"]: break
				screen._process(0.1)
				await process_frame
			if screen.mode == "review": screen._accept()
			for _frame in range(60):
				if screen.mode != "review": break
				await process_frame
	print(key, " said ", said, " mode ", screen.mode)
	for bubble: Node in screen.hud.find_children("TalkBubble*", "Control", true, false):
		_check((bubble as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s: a bubble takes no touch" % key)
	_check(screen.journey.chapter_complete(), "%s: played to its end" % key)
	# The level's ending plays first, whole, with its own line in it.
	for _frame in range(3000):
		if not screen.ending_flow.playing(): break
		screen.ending_flow._player.advance(1.0 / 30.0)
	for line: Dictionary in screen.level_talk.cues.talk("scene:dong"):
		if line.has("speaker"): _check(line.id in said, "%s: the ending says %s" % [key, line.id])
	_licks = 0
	_elder = screen.world.talkers.elder.position
	await _talk_through(screen)
	_check(screen.world.talkers.elder.position.is_equal_approx(_elder), "%s: and he stays there" % key)
	_check(_licks == 1, "%s: its film is in the closing talk, once" % key)
	_check(screen.mode == "complete" and screen.overlay.visible, "%s: the end card follows the closing talk" % key)
	await _close(screen)

## Leaves in the middle of the opening, comes back to it from the top, pauses it, and skips it.
func _skipped(key: String) -> void:
	var screen: Node = await _open(key, "skipped")
	var first := str(screen.level_talk.run.line().get("id", ""))
	_read(screen)
	await _close(screen)
	screen = await _open(key, "skipped")
	_same([screen.level_talk.talking(), screen.level_talk.run.line().get("id", "")], [true, first], key + ": left in the middle, the talk plays from the top")
	_read(screen)
	var held := str(screen.level_talk.run.line().get("id", ""))
	screen._pause()
	_check(screen.mode == "paused" and screen.overlay.visible, key + ": a talk can be paused")
	_read(screen)
	screen.level_talk.resume()
	_same([screen.mode, screen.level_talk.run.line().get("id", "")], [LevelTalk.MODE, held], key + ": Resume goes on from the same line")
	(screen.level_talk.view.get_node("TalkSkip") as Button).pressed.emit()
	await _talk_through(screen)
	_same(screen.mode, "play", key + ": Skip goes straight to play")
	await _close(screen)
	screen = await _open(key, "skipped")
	_same(screen.mode, "ready", key + ": a skipped talk stays skipped")
	await _close(screen)

func _same(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s: %s, not %s" % [label, actual, expected])

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
