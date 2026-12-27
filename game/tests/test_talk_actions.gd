extends SceneTree
## What characters do as they talk (services/talk_actions.gd, presentation/talk/talk_acts.gd): the tags come out of the words
## everywhere, every line of every talk file asks only for what its character can do, and an action plays once, on time.
## It also prints the clips the actions still wait for; until they are made each plays something plainer.
const TalkActions = preload("res://services/talk_actions.gd")
const TalkScript = preload("res://services/talk_script.gd")
const TalkCues = preload("res://services/talk_cues.gd")
const TalkVoice = preload("res://services/talk_voice.gd")
const TalkActs = preload("res://presentation/talk/talk_acts.gd")
const TalkCamera = preload("res://presentation/talk/talk_camera.gd")
const TalkView = preload("res://presentation/talk/talk_view.gd")
const TalkSticker = preload("res://presentation/talk/talk_sticker.gd")
const Feelings = preload("res://presentation/feelings.gd")
const Talker = preload("res://presentation/kit/talker.gd")
const Spirit = preload("res://presentation/spirit_visual.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const FIXTURES := "res://tests/fixtures/talk/"
const ROW := ["clip", "act", "until", "turn", "hold", "hit", "sound", "shake", "makes", "mood", "play"]
const STEP := 1.0 / 30.0
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_words()
	_lines()
	_tables()
	_files()
	_wrong()
	_character()
	_pip()
	_acts()
	_typing()
	_camera()
	print("TALK ACTIONS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _words() -> void:
	for each: Array in [
			["Is that MY shell? <claw_snap> Hands off!", "Is that MY shell? Hands off!", [18]],
			["<claw_snap> Hands off!", "Hands off!", [0]],
			["Hands off! <claw_snap>", "Hands off!", [10]],
			["Hands off!<claw_snap>", "Hands off!", [10]],
			["One. <nod> <claw_snap> Two.", "One. Two.", [5, 5]],
			["No tag, 1 > 0.", "No tag, 1 > 0.", []]]:
		var read := TalkActions.take(each[0])
		_same([read.text, read.acts.map(func(act: Dictionary) -> int: return act.at)], [each[1], each[2]], each[0])
	var asked := func(tag: String) -> Array:
		var act: Dictionary = TalkActions.take(tag).acts[0]
		return [act.who, act.do, act.to]
	_same(asked.call("<claw_snap>"), ["", "claw_snap", ""], "The speaker, at whoever they talk to")
	_same(asked.call("<cane_point:lift>"), ["", "cane_point", "lift"], "at something else")
	_same(asked.call("<crab:claw_shake>"), ["crab", "claw_shake", ""], "somebody else")
	_same(asked.call("<crab:claw_shake:blue>"), ["crab", "claw_shake", "blue"], "at somebody else")
	var text := "Off you go, {name}. Quick!"
	_same(TalkActions.moved([{"at": 20}, {"at": 4}], text, "Mo").map(func(act: Dictionary) -> int: return act.at), [16, 4], "A name moves only what comes after it")

func _lines() -> void:
	var level := {"scenes": [{"trigger": "open", "lines": [
		{"speaker": "crab", "place": "panel", "mood": "mad", "text": ["One. <claw_snap> Two.", "Three."]},
		{"speaker": "orange", "place": "moment", "variants": {"calm": ["<hop> Hm."], "cheery": ["Yes! <spin>"]}},
		{"choice": "orange", "options": [{"text": "Go <hop>", "leads_to": [{"speaker": "elder", "place": "panel", "text": ["<nod> Good."]}]}, {"variants": {"calm": "Stay <hop>", "cheery": "Wait"}}]},
		{"speaker": "elder", "place": "bubble", "text": ["Well, {name}, <nod> yes."], "text_without_name": ["Well <nod> yes."]},
		{"speaker": "elder", "place": "panel", "text": ["<nod> *CLONK*"]}]}]}
	var lines: Array = TalkCues.pages(TalkScript.spoken(TalkScript.lines(level), {"orange": "calm"}))
	_check(not var_to_str(lines).contains("<"), "No page, reply or answer keeps a tag, wherever it is shown")
	_same(lines.map(func(line: Dictionary) -> int: return line.get("acts", []).size()), [1, 0, 1, 1, 1], "Each page has its own actions")
	_same([lines[2].text, lines[2].replies[0].text, lines[2].replies[1].text, lines[2].replies[0].then[0].acts[0].do], ["Hm.", "Go", "Stay", "hop"], "A picked answer is done as it is said")
	_same([TalkCues.words(lines[3], "Mo"), TalkCues.acts(lines[3], "Mo")[0].at, TalkCues.words(lines[3], ""), TalkCues.acts(lines[3], "")[0].at], ["Well, Mo, yes.", 10, "Well yes.", 5], "With a name and without")
	_same(lines[4].get("cue", ""), "talk_clonk", "A noise with a tag is still a noise")
	_same(TalkCues.pages(lines).map(func(line: Dictionary) -> Array: return [line.text, line.get("acts", [])]), lines.map(func(line: Dictionary) -> Array: return [line.text, line.get("acts", [])]), "Read twice it is the same")
	_same(var_to_str(TalkVoice.plan("crab", lines[0].text, "mad")), var_to_str(TalkVoice.plan("crab", "One. Two.", "mad")), "and it sounds as it did")

## Every row says only what a row may, and can be played now, with its clip or with something plainer.
func _tables() -> void:
	var known: Array[String] = []
	for file: String in DirAccess.get_files_at(TalkActions.FOLDER):
		if file.get_extension() == "json" and not TalkActions.table(file.get_basename()).is_empty(): known.append(file.get_basename())
	_check(["crab", "elder", "otter", "pip"].all(func(id: String) -> bool: return id in known), "Everyone who talks has actions: %s" % [known])
	for id: String in known:
		var speaker := "blue" if id == "pip" else id
		for action: String in TalkActions.table(id).keys() + TalkActions.PLAIN:
			var label := "%s %s" % [id, action]
			var own: Dictionary = TalkActions.table(id).get(action, {})
			var row := TalkActions.row(speaker, action)
			_check(own.keys().all(func(key: String) -> bool: return key in ROW), "%s has only what a row has: %s" % [label, own.keys()])
			_check(row.has("clip") or row.has("play") or TalkActions.length(row.get("act", [])) > 0.0, "%s can be played" % label)
			if row.has("sound"): _check(SoundCues.CUES.has(row.sound) and row.has("hit"), "%s sounds as it lands" % label)
			if row.has("mood"): _check(Feelings.LIST.has(row.mood), "%s has a face there is" % label)
			if row.has("makes"): _check(TalkActions.has("blue", row.makes), "%s makes a pip do something it can" % label)
			var act: Array = row.get("act", [])
			if act.is_empty(): continue
			_check(act.all(func(key: Array) -> bool: return key[1].keys().all(func(part: String) -> bool: return Feelings.POSE.has(part))), "%s poses only what a pose has" % label)
			_check(act[0][1].is_empty() and act[-1][1].keys().all(func(part: String) -> bool: return part == "spin" and int(act[-1][1].spin) % 360 == 0), "%s begins and ends at rest" % label)
		var left := TalkActions.waiting(id)
		if not left.is_empty(): print("WAITING FOR CLIPS, %s: %s" % [id, ", ".join(left)])
	_same([TalkActions.row("crab", "cane_point"), TalkActions.row("card", "nod"), TalkActions.row("otter", "nope")], [{}, {}, {}], "An action is only its own character's")
	_check(TalkActions.row("elder", "wave").get("clip", "") == "wave" and TalkActions.row("elder", "nod").has("act"), "A plain name is the character's own clip, else the pose")

## Every line of the game and of the tests asks only for what is there.
func _files() -> void:
	for folder: String in [TalkScript.FOLDER, FIXTURES]:
		for file: String in DirAccess.get_files_at(folder) if DirAccess.dir_exists_absolute(folder) else PackedStringArray():
			if file.get_extension() != "json": continue
			for wrong: String in TalkActions.problems(TalkScript.read(folder + file)): _check(false, "%s, %s" % [file, wrong])
			checks += 1

func _wrong() -> void:
	var with := func(text: String) -> Array[String]:
		return TalkActions.problems({"spots": {"lift": [0, 0]}, "scenes": [{"trigger": "done", "lines": [{"speaker": "crab", "text": ["Hm.", text]}]}]})
	for good: String in ["<claw_snap>", "<claw_point:lift>", "<claw_point:elder>", "<claw_point:you>", "<elder:cane_tap:blue>", "<nod>", "<both:hop>", "{name} <wave:friend>"]:
		_same(with.call(good), [] as Array[String], "%s is fine" % good)
	for bad: Array in [["<claw_snip>", "crab has no action claw_snip"], ["<cane_point>", "crab has no action cane_point"], ["<claw_point:lft>", "no spot lft"], ["<blue:claw_snap>", "blue has no action claw_snap"], ["<claw_snap", "a tag is not closed"], ["<hop>", "crab has no action hop"], ["<claw_point:lift:blue>", "no spot lift:blue"]]:
		_same(with.call(bad[0]), ["done, \"%s\": %s" % bad] as Array[String], "%s is found, with its line" % bad[0])
	var deep := {"scenes": [{"trigger": "done", "lines": [{"choice": "orange", "options": [{"variants": {"calm": "<cane_tap> A"}, "leads_to": [{"speaker": "elder", "variants": {"calm": ["<claw_snap> B"]}, "text_without_name": ["<claw_snap> C"]}]}]}]}]}
	_same(TalkActions.problems(deep).size(), 3, "In answers, what follows them, every personality and the line without a name")

## A character turns, does it once, lands when its row says, and goes back; tapped through it only takes a held pose.
func _character() -> void:
	var crab: Node3D = Talker.new()
	root.add_child(crab)
	crab.setup("crab", 0.0)
	var rest := func() -> Array: return [crab.acting(), crab._body.transform.is_equal_approx(Transform3D.IDENTITY)]
	var run := func(seconds: float, reduced := false) -> void:
		for _step in ceili(seconds / STEP): crab.advance(STEP, PackedVector3Array(), reduced)
	var hits: Array = []
	var landed := func() -> void: hits.append(snappedf(crab._did, 0.05))
	var row := TalkActions.row("crab", "claw_snap")
	var side := Vector3(-3, 0, -0.5)
	crab.feel("mad", 0.5, true)
	crab.do_action(row, side, landed, false)
	run.call(0.1)
	_check(crab._did < 0.0 and hits.is_empty(), "It turns first")
	run.call(0.35)
	_check(absf(wrapf(atan2(side.x, side.z) - crab.rotation.y, -PI, PI)) < 0.4 and crab._did >= 0.0, "all the way to its target, then starts (%.2f)" % crab.rotation.y)
	run.call(6.0)
	_check(hits.size() == 2 and hits[0] >= 0.5 and hits[0] < 0.65, "It lands twice, on time: %s" % [hits])
	_same(rest.call(), [false, true], "and it stands as before")
	run.call(1.5)
	_check(absf(crab.rotation.y) < 0.1, "facing the way it stood")
	hits.clear()
	crab.do_action(row, side, landed, true)
	run.call(2.0, true)
	_check(hits.is_empty() and crab._clip == "idle" and absf(crab.rotation.y - atan2(side.x, side.z)) < 0.01, "Reduce motion only turns it")
	crab.let_go()
	_check(not crab.acting(), "until the line is over")
	crab.do_action(row, side, landed, false)
	crab.feel("sad", 0.5, true)
	_check(not crab.acting(), "Its next line ends it")
	crab.free()
	var elder: Node3D = Talker.new()
	root.add_child(elder)
	elder.setup("elder", 0.0)
	var point := TalkActions.row("elder", "cane_point").merged({"hold": true})
	elder.do_action(point, side, Callable(), false, true)
	elder.advance(STEP, PackedVector3Array(), false)
	_check(elder.acting() and elder._clip == point.clip and elder._did >= elder._long(), "Tapped through, a held pose is there at once")
	for _step in 200: elder.advance(STEP, PackedVector3Array(), false)
	_check(elder.acting(), "and stays")
	elder.let_go()
	_check(elder._clip == "idle" and not elder.acting(), "until it is let go")
	elder.do_action(TalkActions.row("elder", "cane_tap"), Vector3.INF, Callable(), false)
	elder.let_go()
	_check(elder.acting(), "What is not held finishes by itself")
	elder.free()

func _pip() -> void:
	var pip: Node3D = Spirit.new()
	root.add_child(pip)
	pip.advance_motion(Vector3.ZERO, STEP, false)
	for action: String in TalkActions.table("pip"):
		var row := TalkActions.row("blue", action)
		if not row.has("act"): continue
		var away := [0.0]
		pip.do_action(row, Vector3.INF, Callable(), false)
		for _step in ceili(TalkActions.length(row.act) / STEP) + 2:
			pip.advance_motion(Vector3.ZERO, STEP, false)
			away[0] = maxf(away[0], pip.upper_body.position.length() + pip.facing.position.length() + pip.upper_body.rotation.length() + absf(pip.head.rotation.x) + absf(pip.head.rotation.z) + absf(pip.upper_body.scale.y - 1.0))
		_check(away[0] > 0.1, "A pip's %s can be seen (%.2f)" % [action, away[0]])
		_check(not pip.acting() and pip.facing.position.y == 0.0 and pip.feet[0].rotation.y == 0.0, "and it stands again after %s" % action)
	pip.do_action(TalkActions.row("blue", "hop"), Vector3.INF, Callable(), true)
	_check(not pip.acting(), "Reduce motion: no hop")
	pip.do_action(TalkActions.row("blue", "spin"), Vector3.INF, Callable(), false)
	for _step in 20: pip.advance_motion(Vector3(0.1, 0, 0), STEP, false)
	_check(not pip.acting(), "Walking on ends it")
	pip.free()

class Heard extends Node:
	var cues: Array = []
	func play_fixed_cue(cue: String) -> void: cues.append(cue)

## A line's actions, by whoever does them, at whoever they talk to.
func _acts() -> void:
	var here := {"crab": Talker.new(), "p0": Spirit.new(), "p1": Spirit.new()}
	for id: String in here: root.add_child(here[id])
	here.crab.setup("crab", 0.0)
	here.p1.position = Vector3(1, 0, 1)
	var acts := TalkActs.new()
	var heard := Heard.new()
	var to: Array = []
	var shaken: Array = []
	var looks: Array = []
	acts.soundscape = heard
	acts.figure = func(id: String) -> Node3D: return here.get(id)
	acts.aimed = func(id: String, whom: String) -> Dictionary:
		to.append([id, whom])
		return {"at": here[whom].global_position, "ids": [whom]} if here.has(whom) else {"at": Vector3.INF, "ids": []}
	acts.shake = func(gain: float) -> void: shaken.append(gain)
	acts.look = func(id: String, _at: Vector3) -> void: looks.append(id)
	var line := func(speaker: String, text: String) -> void: acts.line(TalkActions.take(text).acts, speaker)
	line.call("p1", "Yours?")
	line.call("crab", "MINE! <claw_snap> Off!")
	acts.reached(5)
	_check(not here.crab.acting(), "Not before its letter")
	acts.reached(6)
	_check(here.crab.acting() and to == [["crab", "p1"]], "Then at whoever spoke before: %s" % [to])
	acts.reached(10)
	_same(to.size(), 1, "and once")
	for _step in 90: here.crab.advance(STEP, PackedVector3Array(), false)
	_same([heard.cues, shaken], [["item_down_shell_1", "item_down_shell_1"], [0.5, 0.5]], "It is heard and felt as it lands")
	_check(here.p1._bonk_age < Spirit.BONK_DURATION and here.p1._bonk_away.x > 0.5, "and the pip it snaps at flinches, away from it")
	_check(here.p0._bonk_age >= Spirit.BONK_DURATION, "The other one does not")
	acts.stop()
	to.clear()
	line.call("p0", "Look. <crab:claw_shake> There. <nod>")
	acts.through()
	_check(not here.crab.acting() and not here.p0.acting(), "Tapped through, nothing is made up for")
	line.call("p0", "<crab:claw_shake> <hop> There.")
	acts.reached(0)
	_check(here.crab.acting() and here.p0.acting() and to[0] == ["crab", "p0"], "Somebody else does it to the speaker: %s" % [to])
	acts.stop()
	_check(not here.crab.acting() and not here.p0.acting() and "p0" in looks and "crab" not in looks, "Left or skipped, everyone stops")
	acts.reduced = true
	heard.cues.clear()
	here.p1._bonk_age = Spirit.BONK_DURATION
	line.call("crab", "<claw_snap> Off!")
	acts.reached(0)
	for _step in 90: here.crab.advance(STEP, PackedVector3Array(), true)
	_check(heard.cues.is_empty() and here.p1._bonk_age >= Spirit.BONK_DURATION, "Reduce motion: no snap, no flinch, no sound")
	acts.reduced = false
	line.call("elder", "<cane_tap> Hm.")
	acts.reached(0)
	_same(heard.cues, ["cane_tap"], "Somebody who is not here is only heard")
	acts.stop()
	for id: String in here: here[id].free()
	heard.free()

class Told extends RefCounted:
	var letters: Array = []
	var left := false
	func reached(count: int) -> void: letters.append(count)
	func through() -> void: left = true

## The panel says how far its letters are, all of them at the end, and that a tap brought the rest.
func _typing() -> void:
	var view: Control = TalkView.new()
	root.add_child(view)
	view.open(func() -> Control: return TalkSticker.new(), [] as Array[Button])
	var told := Told.new()
	view.acts = told
	var text := "Words that take a while."
	view.say({"place": "panel"}, "elder", text, 1.0, Callable())
	view._process(0.1)
	_check(told.letters.is_empty(), "Nothing before the first letter")
	for _step in 200: view._process(0.05)
	var steady := range(1, told.letters.size()).all(func(at: int) -> bool: return told.letters[at] >= told.letters[at - 1])
	_check(steady and told.letters.back() == text.length(), "The letters are told as they come, to the last")
	told.letters.clear()
	told.left = false
	view.say({"place": "panel"}, "elder", text, 1.0, Callable())
	view.tapped()
	_check(told.left and told.letters.is_empty(), "A tap through is told as one")
	view.hold(true)
	view.say({"place": "panel"}, "elder", text, 1.0, Callable())
	for _step in 20: view._process(0.1)
	_check(told.letters.is_empty(), "A pause tells nothing")
	view.acts = null
	root.remove_child(view)
	view.free()

func _camera() -> void:
	var lens: Camera3D = TalkCamera.new()
	root.add_child(lens)
	lens.cut(TalkCamera.view(Vector3.ZERO, 0.0, 14.0, 2.5))
	var home := lens.position
	lens.kick(0.5)
	var most := 0.0
	for _step in 30:
		lens._process(STEP)
		most = maxf(most, lens.position.distance_to(home))
	_check(most > 0.0005 and most < 0.03, "A small shake (%.4f m)" % most)
	_check(lens.position.is_equal_approx(home), "and the view is back where it was")
	lens.free()

func _same(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s: %s, not %s" % [label, actual, expected])

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
