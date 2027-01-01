extends SceneTree
## Talking characters in a level (presentation/level_talk.gd, services/talk_cues.gd): the cues by themselves, then, with
## the story on (tests/test_story_level_talk.gd), a whole level's talks played through its own solo screen, start to end card. Each line speaks once, in its order; a bubble
## never pauses the turn or takes a touch; the name hook goes on without a name; Skip leaves at once.
const Preview = preload("res://relay_preview.gd")
const Journey = preload("res://services/relay_journey.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")
const TalkCues = preload("res://services/talk_cues.gd")
const CastNames = preload("res://services/cast_names.gd")
const TalkScript = preload("res://services/talk_script.gd")
const TalkRun = preload("res://services/talk_run.gd")
const LevelTalk = preload("res://presentation/level_talk.gd")
const SoundWord = preload("res://presentation/talk/sound_word.gd")
const Witness = preload("res://tests/chapter_witness.gd")
const Dressing = preload("res://content/dressing/catalog.gd")
const StoryLayer = preload("res://content/story/layer.gd")
const StandInWords = preload("res://tests/stand_in_words.gd")
## The level with the most kinds of talk in it, and stand-in words for those that need more than a line.
const KEY := "pip-school@1"
const HELLO := {"speaker": "elder", "mood": "normal", "place": "panel", "text": ["Hello."]}
const LINES := {
	"school_19": [{"speaker": "elder", "mood": "normal", "place": "bubble", "text": ["Boing."]}, {"picture": ""}],
	"school_20": [HELLO, {"speaker": "elder", "mood": "normal", "place": "panel", "text": ["Hello."], "mark": "m3"}, {"choice": "orange", "options": [{"text": "Yes.", "leads_to": [{"picture": "", "mark": "m2"}]}, {"text": "No."}]}],
	"school_21": [{"speaker": "elder", "mood": "normal", "place": "panel", "text": ["<elder:sit> Hello."]}],
}
var checks := 0
var failures := 0
var directory := ""
var _films: Array = []
var _elder := Vector3.ZERO
## Behind the building as the level stands it (m).
const SCHOOL_BACK := -6.3

## A solo journal on a full phone, until it is not.
class Disk extends Journey:
	var full := false
	func accept_recording(recorded: Dictionary) -> bool:
		if not full: return super(recorded)
		last_error = "The phone is full."
		return false

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	directory = "user://level-talk-%s" % Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_recursive_absolute(directory)
	_cues()
	_runs()
	_script()
	if Index.story_on():
		if Registry.talk(KEY).is_empty(): StandInWords.write(KEY, directory.path_join(""), LINES)
		_words(KEY)
		await _chatter()
		await _old_replay()
		await _played(KEY)
		await _skipped(KEY)
		TalkScript.folder = TalkScript.FOLDER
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
	var lying := TalkCues.new()
	spoke.clear()
	lying.line_due.connect(func(line: Dictionary) -> void: spoke.append(line.id))
	lying.setup([{"id": "lying", "on": "spot", "at": [0, 0], "items": {"ball": "shelf"}}])
	lying.turn_began(_state())
	lying.step(_state())
	_same(spoke, [], "A line about an item says nothing while it is gone from its spot, whenever it was taken")
	lying.step(_state({"mechanisms": {"items": {"ball": {"spot": "shelf"}}}}))
	_same(spoke, ["lying"], "It speaks while the item lies there")
	var either := TalkCues.new()
	var due: Array = []
	either.talk_due.connect(func(id: String) -> void: due.append(id))
	either.setup([{"talk": "there", "on": "spot", "full": true, "at": [500, 0], "either": true}])
	var apart := _state({"players": {"p0": {"x": 0, "z": 0}, "p1": {"x": 0, "z": 0}}})
	var arrived := _state({"players": {"p0": {"x": 0, "z": 0}, "p1": {"x": 500, "z": 0}}})
	either.turn_began(apart)
	either.story_only = false
	either.step(apart)
	_same(due, [], "A talk at a spot waits for a pip to be there")
	either.step(arrived)
	either.step(arrived)
	_same(due, ["there"], "The friend's pip beside the live turn sets it off, once")
	_check(either.friends("there", arrived) and not either.friends("there", apart) and not either.friends("there", _state({"players": {"p0": {"x": 500, "z": 0}, "p1": {"x": 500, "z": 0}}})), "and it is the friend's to speak, unless the live pip is there")
	either.again("there")
	either.step(arrived)
	_same(due, ["there", "there"], "A restart may set it off again")
	var paged: Array = TalkCues.pages([{"id": "a", "on": "open", "hook": "ask", "needs_answer": true, "text": ["1 {name}", "2"], "text_without_name": ["1", "2"], "replies": [{"text": "x", "then": [{"id": "r", "text": ["3", "4"]}]}]},
		{"id": "b", "on": "turn", "text": ["5", "6"], "then": [{"id": "c", "text": "7"}]}])
	_same(paged.map(func(line: Dictionary) -> String: return line.id), ["a", "a.2", "b"], "Every page of a full talk is a line of its own")
	_check(paged[0].has("hook") and not paged[0].has("replies") and paged[0].text_without_name == "1" and not paged[1].has("hook") and paged[1].replies[0].then.size() == 2, "The first page keeps the hook and the last the replies")
	_same(paged[2].then.map(func(line: Dictionary) -> String: return line.text), ["6", "7"], "In play the other pages and the answers follow the cue")
	_same(TalkCues.words(hi, {"name": "Sam"}), "Hi Sam", "A line can use the player's name")
	_same(TalkCues.words(hi, {}), "Hi", "Without a name the line has its own words")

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

## Pip chatter off: a scene marked chatter is not said and counts as had; an unmarked one, here Pip School's, is said.
func _chatter() -> void:
	var screen: Node = await _open(KEY, "chatter")
	var talk: RefCounted = screen.level_talk
	var said: Array = []
	talk.line_due.connect(func(line: Dictionary) -> void: said.append(line.talk))
	var bubble := {"speaker": "blue", "place": "bubble", "text": ["Boing."]}
	var made: Array = TalkCues.of({"scenes": [{"trigger": "small", "chatter": true, "lines": [bubble]},
		{"trigger": "later", "chatter": true, "lines": [bubble]}, {"trigger": "taught", "lines": [bubble]}]})
	_same(made.map(func(line: Dictionary) -> bool: return line.has("chatter")), [true, true, false], "The mark goes with its scene's cue")
	talk._due(made[0])
	_same(said, ["small"], "Chatter is said unless it is turned off")
	talk.clear()
	said.clear()
	screen.settings.pip_chatter = false
	talk._due(made[1])
	_same([said, talk.run.due(talk._id("later"))], [[], false], "Off, it is not said and counts as had")
	talk._due(made[2])
	_same(said, ["taught"], "An unmarked line is still said")
	said.clear()
	screen.settings.pip_chatter = true
	talk._due(made[1])
	_same(said, [], "Back on, what was passed over stays quiet")
	await _close(screen)

## What a cue says about one line or answer stays there, a scene may be a part of a longer talk, and one with no words may point.
func _script() -> void:
	var elder := {"speaker": "elder", "place": "panel", "text": ["One", "Two"]}
	var made: Array = TalkCues.of({"scenes": [{"trigger": "hello", "lines": [elder, elder, {"choice": "orange", "options": [{"text": "Stay"}, {"text": "Go"}]}]},
		{"trigger": "then", "lines": [elder]}, {"trigger": "stood", "lines": []}, {"trigger": "nothing", "lines": []}],
		"cues": {"hello": {"on": "open", "talk": "open", "hook": "ask", "hook_at": 1, "needs_answer": true, "leaves": 1}, "then": {"on": "open", "talk": "open"},
		"stood": {"on": "still", "after": 0.0, "while": "pad:plate", "points": "finish"}}})
	_same(made.map(func(line: Dictionary) -> bool: return line.has("hook") and line.has("needs_answer")), [false, true, false, false], "One line asks")
	_same(made[1].replies.map(func(reply: Dictionary) -> String: return str(reply.get("does", ""))), ["", "leave"], "One answer leaves")
	# A picture asks for the lines it brings too: all of them, every page, or none.
	var brought: Array = TalkCues.pages(TalkCues.of({"scenes": [{"trigger": "given", "lines": [{"picture": ""}, elder, elder]}],
		"cues": {"given": {"on": "open", "talk": "open", "hook": "ask", "hook_at": 0, "hook_to": 1, "needs_answer": true}}}))
	for answer: String in ["", "yes"]:
		var asks := _run_of()
		var shown: Array = []
		asks.line_up.connect(func(line: Dictionary, _replies: Array) -> void: shown.append(line.id))
		asks.start("given", brought)
		asks.hook_answered(answer)
		for _line in 6: asks.go_on()
		_same(shown.size(), 2 if answer.is_empty() else 5, "What a hook brings is had together (%s)" % answer)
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
	var lines: Array = TalkCues.pages(TalkCues.of(StoryLayer.told(TalkScript.read(Registry.talk(key)), Dressing.STORIES[key])))
	var stages: Array = Registry.definition(key).stages.map(func(stage: Dictionary) -> String: return str(stage.id))
	var ids: Array = lines.map(func(line: Dictionary) -> String: return str(line.id))
	_check(not lines.is_empty() and ids.all(func(id: String) -> bool: return ids.count(id) == 1), "%s has a talk file, every id once" % key)
	for line: Dictionary in lines:
		_check(not line.has("stage") or line.stage in stages, "%s: %s names a stage of the level" % [key, line.id])
		_check(not line.has("hook") or LevelTalk.HOOKS.has(line.hook), "%s: %s asks for a known hook" % [key, line.id])
		_line_words(key, line, TalkCues.full(line))

func _line_words(key: String, line: Dictionary, full: bool) -> void:
	if line.get("pairs") is Dictionary:
		for variants: Dictionary in line.pairs.values():
			var one := line.duplicate()
			one.erase("pairs")
			_line_words(key, one.merged({"variants": variants}), full)
		return
	if line.get("variants") is Dictionary:
		var each := line.duplicate()
		each.erase("variants")
		for words: Variant in line.variants.values(): _line_words(key, each.merged({"text": "".join(words) if words is Array else words}, true), full)
		return
	# The pips' names are always there (services/cast_names.gd called()).
	var text := CastNames.put(str(line.get("text", "")), CastNames.called())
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
	screen.journey = Disk.new(directory.path_join(name + ".json"), null, key)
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

## A turn played again, beside a live one too, talks as it did; the live pips keep the personality picked since.
func _old_replay() -> void:
	var screen: Node = await _open(KEY, "old-replay")
	var talk: RefCounted = screen.level_talk
	screen.settings["personality"] = "grumbly"
	talk._cast()
	talk.notes.keep("e".repeat(64), {"tempers": {"p0": "calm", "p1": "calm"}, "me": "p0", "said": [[0, "old_line"]]})
	talk.cues.setup([{"id": "old", "talk": "old_line", "on": "tick", "speaker": "elder", "mood": "normal", "place": "bubble", "text": "Boing."}])
	talk._replay("e".repeat(64))
	_check(talk._tempers.get(talk.mine()) == "grumbly", "Live words keep the pick: %s" % [talk._tempers])
	var as_then: Array = []
	talk.line_due.connect(func(_line: Dictionary) -> void: as_then.append(talk._tempers.duplicate()))
	talk.replay_step(0)
	_check(as_then.size() >= 1 and as_then[0].get("p0") == "calm", "The replayed line is said as it was: %s" % [as_then])
	_check(talk._tempers.get(talk.mine()) == "grumbly", "and the pick is back after it")
	await _close(screen)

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

## A film in the closing talk.
func _watch_film(screen: Node) -> void:
	var film: Node = screen.ending_flow._player
	_check(screen.world.talkers.elder.position.is_equal_approx(_elder), "The character stands where the ending left it")
	_films.append(screen.level_talk.run.line().get("picture", {}).get("look", ""))
	_check(not screen.level_talk.view.panel._open, "The plank goes down as a film starts, so none of the last line is back for a moment after it")
	for _frame in range(900):
		if not screen.ending_flow.playing(): break
		film.advance(1.0 / 30.0)
	await process_frame
	if _films.size() > 1: return
	_check(screen.mode == LevelTalk.MODE and screen.level_talk.talking() and screen.level_talk.run.line().get("speaker") == "elder", "The talk goes on with the character (%s)" % screen.level_talk.run.line())

## Taps a full talk through, taking the first reply of every question, with the talk's and the camera's clocks by hand.
func _talk_through(screen: Node) -> int:
	var talk: RefCounted = screen.level_talk
	var taps := 0
	for _step in 4000:
		if not talk.talking(): break
		var black: Control = screen.ending_flow._curtain
		if is_instance_valid(black): black.advance(0.1)
		if screen.ending_flow.playing():
			if screen.ending_flow._player != null: await _watch_film(screen)
			continue
		if talk.run.running:
			taps += 1
			if talk.view._out and not talk.run.replies().is_empty(): ((talk.view.moment if talk.view.moment.shown() else talk.view.panel).answers.buttons()[0] as Button).pressed.emit()
			else: _tap(screen)
		if talk.view != null: talk.view._process(0.1)
		if is_instance_valid(talk.shot) and talk.shot.is_processing(): talk.shot._process(0.1)
		# Its lens too, or a line never sees it arrive.
		if is_instance_valid(talk.shot) and is_instance_valid(talk.shot._lens) and talk.shot._lens.is_processing(): talk.shot._lens._process(0.1)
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
			var quiet: bool = Registry.saves_last_turn(key) and recorded == evidence.pairs[-1].turns[-1]
			screen.journey.full = quiet
			if screen.mode == "ready": screen._begin()
			for _tick in range(4000):
				# A stage's last words are read before the next one.
				if screen.mode == LevelTalk.TAIL_MODE:
					screen.level_talk.bubbles.advance(1.0 / 30.0)
					continue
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
				# The last words are read out before the turn's card.
				screen.level_talk.bubbles.advance(0.1)
				screen._process(0.1)
				await process_frame
			if quiet:
				# The very last turn asks nothing. A phone that could not keep it says so, and Try again goes on from there.
				_check(screen.mode == "save_error" and screen.overlay.visible and not screen.journey.chapter_complete(), "%s: a last turn that was not saved says so (%s)" % [key, screen.mode])
				screen.journey.full = false
				screen._show_review()
				_check(screen.mode != "review" and screen.journey.chapter_complete(), "%s: its last turn is saved without a card (%s)" % [key, screen.mode])
				for _frame in range(600):
					if screen.ending_flow.playing(): break
					_check(screen.mode != "turn_wait" or not screen.overlay.visible, "%s: no card stands before its ending" % key)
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
	# The level's ending plays first, whole, with its own line in it. One pip goes the long way round in it without a jump, and
	# what the scene shows on it is seen on nobody else.
	var strikes := 0
	var shown := 0
	var rang := false
	var behind := 0
	var leap := 0.0
	var climbs: Node3D = screen.world.actors[screen.ending_flow._player.slots.carrier]
	var waits: Node3D = screen.world.actors[screen.ending_flow._player.slots.other]
	var last := climbs.position
	var noise := str(TalkCues.pages(screen.level_talk.cues.talk("scene:dong"))[0].text)
	for _frame in range(3000):
		if not screen.ending_flow.playing(): break
		screen.ending_flow._player.advance(1.0 / 30.0)
		if not screen.ending_flow.playing(): break
		leap = maxf(leap, climbs.position.distance_to(last))
		last = climbs.position
		if climbs.position.z < SCHOOL_BACK: behind += 1
		if climbs._tongue != null and climbs._tongue.visible:
			shown += 1
			rang = rang or absf(screen.world.find_child("SchoolBell", true, false).rotation.z) > 0.02
		_check(waits._tongue == null, "%s: the other pip shows nothing of it" % key)
		var picture: Rect2 = screen.ending_flow.shown().grow(1.0)
		for word: Control in screen.overlay.get_children().filter(func(node: Node) -> bool: return node is SoundWord and not node.is_queued_for_deletion()):
			if not word.has_meta("seen"): strikes += 1
			word.set_meta("seen", true)
			word._process(1.0 / 30.0)
			_check(not word.visible or picture.encloses(word.get_global_rect()), "%s: a noise's own word stays in the picture (%s in %s)" % [key, word.get_global_rect(), picture])
			_check((word.get_child(0) as Label).text == noise, "%s: the word is the noise alone (%s)" % [key, (word.get_child(0) as Label).text])
			_check(word.find_children("*", "TextureRect", true, false).is_empty(), "%s: nobody's face is on it" % key)
		for bubble: Control in screen.overlay.find_children("TalkBubble*", "Control", true, false).filter(func(node: Node) -> bool: return not node is Button):
			bubble._process(1.0 / 30.0)
			_check(not bubble.visible or picture.encloses(bubble.get_global_rect()), "%s: a bubble stays clear of the bars (%s in %s)" % [key, bubble.get_global_rect(), picture])
	_check(shown >= 14 and shown <= 28 and rang and not climbs._tongue.visible, "%s: what it shows is a quick boop that moves what it touches (%d frames)" % [key, shown])
	_check(behind >= 8 and leap < 0.5, "%s: it goes the long way round and never jumps (%d frames there, %.2f m in one at most)" % [key, behind, leap])
	_check(strikes == 2, "%s: each noise has its word (%d)" % [key, strikes])
	for line: Dictionary in screen.level_talk.cues.talk("scene:crunch"):
		if line.has("speaker"): _check(line.id in said, "%s: the ending says %s" % [key, line.id])
	_films = []
	_elder = screen.world.talkers.elder.position
	await _talk_through(screen)
	_check(screen.world.talkers.elder.position.is_equal_approx(_elder), "%s: and everybody stays there" % key)
	_check(screen.world.talkers.elder._clip in ["sit_rest", "sit_talk"], "%s: a pose taken in it is kept behind the end card (%s)" % [key, screen.world.talkers.elder._clip])
	screen.world.talkers.elder._stand_up()
	screen.level_talk.closing(func() -> void: pass)
	_check(screen.world.talkers.elder._clip in ["sit_rest", "sit_talk"], "%s: and taken when the talk was heard before (%s)" % [key, screen.world.talkers.elder._clip])
	screen.world.talkers.elder._stand_up()
	screen.level_talk.tell("done", func() -> void: pass)
	(screen.level_talk.view.get_node("TalkSkip") as Button).pressed.emit()
	await _talk_through(screen)
	_check(screen.world.talkers.elder._clip in ["sit_rest", "sit_talk"], "%s: and when it is skipped (%s)" % [key, screen.world.talkers.elder._clip])
	_same(_films, ["pip_school_film_2", "pip_school_film_3"], "%s: its films are in the closing talk, once each" % key)
	_check(screen.mode == "complete" and screen.overlay.visible, "%s: the end card follows the closing talk" % key)
	await _close(screen)

## Leaves in the middle of the opening, comes back to it from the top, pauses it, and skips it.
func _skipped(key: String) -> void:
	var size := root.size
	root.size = Vector2i(1600, 720)
	var screen: Node = await _open(key, "skipped")
	var shot: Node = screen.level_talk.shot
	var behind: Array = shot._whole().filter(func(each: Array) -> bool: return shot._on_screen(shot._wide, each[0], each[1], shot._aspect()).intersects(shot._sticker()))
	_same([shot._whole().size() > 1, behind], [true, []], key + ": on a phone nobody is behind the speaker's sticker as the talk opens")
	root.size = size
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
