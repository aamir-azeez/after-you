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
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const TrailKit = preload("res://presentation/kit/trail_kit.gd")
const VoiceBox = preload("res://presentation/kit/voice_box.gd")
const GoesRound = preload("res://presentation/kit/goes_round.gd")
const Pad = preload("res://presentation/kit/pieces/pad.gd")
const Goal = preload("res://presentation/kit/pieces/goal.gd")
const Spirit = preload("res://presentation/spirit_visual.gd")
const Look = preload("res://presentation/spirit_look.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const FIXTURES := "res://tests/fixtures/talk/"
const Room = preload("res://presentation/talk/talk_room.gd")
const Cast = preload("res://presentation/talk/talk_cast.gd")
const TalkShot = preload("res://presentation/talk/talk_shot.gd")
const ROW := ["clip", "act", "until", "turn", "behind", "partly", "hold", "rest", "talks", "sweep", "near", "reach", "hit", "sound", "shake", "makes", "mood", "play", "hold_at", "rocks", "face", "after", "voice", "ponder", "to", "turn_rate", "round", "through"]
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
	_sat()
	_pip()
	_acts()
	_turns()
	_laugh()
	_watching()
	_typing()
	_camera()
	_reach()
	_room()
	_goes_round()
	_goes_round_winches()
	_goes_round_posts()
	_sets_off()
	_changes_clip()
	_drawings()
	_drips()
	_leans()
	_bobs()
	_voices()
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
	_same(TalkActions.moved([{"at": 20}, {"at": 4}], text, {"name": "Mo"}).map(func(act: Dictionary) -> int: return act.at), [16, 4], "A name moves only what comes after it")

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
	_same([TalkCues.words(lines[3], {"name": "Mo"}), TalkCues.acts(lines[3], {"name": "Mo"})[0].at, TalkCues.words(lines[3], {}), TalkCues.acts(lines[3], {})[0].at], ["Well, Mo, yes.", 10, "Well yes.", 5], "With a name and without")
	var both: Dictionary = TalkCues.pages([{"id": "x", "on": "open", "text": "{orange_name}, <nod> {blue_name}! <hop> Go."}])[0]
	var called := {"orange_name": "Mo", "blue_name": "Ottoline"}
	_same([TalkCues.words(both, called), TalkCues.acts(both, called).map(func(act: Dictionary) -> int: return act.at)], ["Mo, Ottoline! Go.", [4, 14]], "Both pips' names move what comes after them")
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
			if row.has("near"): _check(row.has("reach") and TalkActions._about(id).clips.has(row.near), "%s has a clip for somebody close, and how far its own goes" % label)
			if row.has("sweep"): _check(bool(row.get("turn", false)) and float(row.sweep[0]) < float(row.sweep[1]), "%s goes from one to the other" % label)
			if row.has("rest"): _check([row.rest, row.get("talks", row.rest)].all(func(clip: String) -> bool: return bool(TalkActions._about(id).clips.get(clip, {}).get("loop", false))), "%s goes on for as long as it takes" % label)
			var act: Array = row.get("act", [])
			if act.is_empty(): continue
			_check(act.all(func(key: Array) -> bool: return key[1].keys().all(func(part: String) -> bool: return Feelings.POSE.has(part))), "%s poses only what a pose has" % label)
			_check(act[0][1].is_empty() and act[-1][1].keys().all(func(part: String) -> bool: return part == "spin" and int(act[-1][1].spin) % 360 == 0), "%s begins and ends at rest" % label)
		var left := TalkActions.waiting(id)
		if not left.is_empty(): print("WAITING FOR CLIPS, %s: %s" % [id, ", ".join(left)])
	_same([TalkActions.row("crab", "cane_point"), TalkActions.row("card", "nod"), TalkActions.row("otter", "nope")], [{}, {}, {}], "An action is only its own character's")
	_check(TalkActions.row("elder", "wave").get("clip", "") == "wave" and TalkActions.row("elder", "nod").has("act"), "A plain name is the character's own clip, else the pose")
	for id: String in ["blue", "keeper", "elder"]: _same([TalkActions.row(id, "face_camera").get("to", ""), TalkActions.row(id, "face_camera").has("turn_rate")], [TalkActions.CAMERA, true], "%s can turn to the player, taking its time" % id)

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
	for good: String in ["<claw_snap>", "<claw_point:lift>", "<claw_point:elder>", "<claw_point:you>", "<elder:cane_tap:blue>", "<nod>", "<both:hop>", "{name} <wave:friend>", "<glance:lift>", "<glance:keeper>"]:
		_same(with.call(good), [] as Array[String], "%s is fine" % good)
	for bad: Array in [["<claw_snip>", "crab has no action claw_snip"], ["<cane_point>", "crab has no action cane_point"], ["<claw_point:lft>", "no spot lft"], ["<blue:claw_snap>", "blue has no action claw_snap"], ["<claw_snap", "a tag is not closed"], ["<hop>", "crab has no action hop"], ["<claw_point:lift:blue>", "no spot lift:blue"], ["<glance:lft>", "no spot lft"]]:
		_same(with.call(bad[0]), ["done, \"%s\": %s" % bad] as Array[String], "%s is found, with its line" % bad[0])
	var deep := {"scenes": [{"trigger": "done", "lines": [{"choice": "orange", "options": [{"variants": {"calm": "<cane_tap> A"}, "leads_to": [{"speaker": "elder", "variants": {"calm": ["<claw_snap> B"]}, "text_without_name": ["<claw_snap> C"]}]}]}]}]}
	_same(TalkActions.problems(deep).size(), 3, "In answers, what follows them, every personality and the line without a name")
	var paired := {"scenes": [{"trigger": "done", "lines": [{"speaker": "blue", "pairs": {"calm": {"calm": ["<hop> A"], "cheery": ["<claw_snap> B"]}, "cheery": {"calm": ["<cane_tap> C"]}}}]}]}
	_same(TalkActions.problems(paired).size(), 2, "and every pair of them")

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
	_check(hits.size() == 2 and absf(hits[0] - float(row.hit[0])) < 0.06 and absf(hits[1] - float(row.hit[1])) < 0.06, "It lands twice, on time: %s" % [hits])
	_same(rest.call(), [false, true], "and it stands as before")
	run.call(1.5)
	_check(absf(crab.rotation.y) < 0.1, "facing the way it stood")
	hits.clear()
	# At two of them: the first hit is the first one's, the second the other's.
	var two := row.merged({"next": Vector3(3, 0, -0.5)})
	var swept: Array = []
	crab.do_action(two, side, func() -> void: swept.append([crab.swept(), signf(sin(crab.rotation.y))]), false)
	run.call(4.0)
	_same(swept, [[false, -1.0], [true, 1.0]], "It goes on from the first to the second between its hits")
	run.call(1.5)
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

## Whoever has sat down stays sat: through what it says and hears next, a tap, the end of the talk and a talk that was skipped.
## It gets up to walk or for a move of its own.
func _sat() -> void:
	var elder: Node3D = Talker.new()
	root.add_child(elder)
	elder.setup("elder", 0.0)
	var run := func(seconds: float, reduced := false) -> void:
		for _step in ceili(seconds / STEP): elder.advance(STEP, PackedVector3Array(), reduced)
	var hits: Array = []
	var row := TalkActions.row("elder", "sit")
	_check(row.has("rest") and row.has("talks") and row.has("hit"), "The character sits by a row of its own")
	elder.do_action(row, Vector3.INF, func() -> void: hits.append(elder._did), false)
	run.call(float(row.hit[0]) - 0.1)
	_check(hits.is_empty() and elder._clip == "sit", "Down he goes, slowly")
	run.call(0.2)
	_check(hits.size() == 1, "and lands once")
	run.call(elder._long())
	_same([elder._clip, elder.acting()], [row.rest, false], "He sits there")
	elder.feel("joy", 1.0, true)
	run.call(0.3)
	_check(elder._clip == row.talks, "says his next words sitting (%s)" % elder._clip)
	run.call(2.0)
	elder.feel("sad", 1.0, false)
	elder.let_go()
	elder.end_action()
	run.call(2.0)
	_check(elder._clip == row.rest, "hears the others out, and stays when it is all over (%s)" % elder._clip)
	elder.do_action(TalkActions.row("elder", "cane_tap"), Vector3.INF, Callable(), false)
	run.call(6.0)
	_check(elder._clip == "idle", "He gets up for another move, and then he stands (%s)" % elder._clip)
	elder.act(["sit"], INF)
	run.call(elder._long() + 4.0)
	_check(elder._clip == row.rest, "A scene sits him down as well (%s)" % elder._clip)
	elder.do_action(TalkActions.row("elder", "cane_tap"), Vector3.INF, Callable(), false)
	run.call(0.3)
	_check(elder._clip == row.rest, "and then he stays sat whatever the talk asks (%s)" % elder._clip)
	elder.act(["idle"], 0.5)
	run.call(1.0)
	_check(elder._clip == "idle", "until the scene gets him up (%s)" % elder._clip)
	elder.settle(row)
	run.call(STEP)
	_check(elder._clip == row.rest and not elder.acting(), "A skipped talk leaves him sat at once")
	elder.walk_to(Vector3(1, 0, 0), 1.0)
	run.call(6.0)
	_check(elder._clip == "idle", "and he walks from there on his feet (%s)" % elder._clip)
	elder.do_action(row, Vector3.INF, func() -> void: hits.append(-1.0), true)
	run.call(1.0, true)
	_check(hits.size() == 1 and elder._clip == row.rest, "With Reduce motion he is just sat (%s)" % elder._clip)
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
		if row.has("hold_at"):
			_check(pip.acting() and pip.facing.position.y > 0.5, "%s is held until it is let go" % action)
			pip.end_action()
			for _step in ceili(TalkActions.length(row.act) / STEP) + 2: pip.advance_motion(Vector3.ZERO, STEP, false)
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
	var blips: Array = []
	func say_blip(who: String, blip: Array) -> void: blips.append([who, float(blip[3])])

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
	var room := [INF]
	acts.aimed = func(id: String, whom: String, _points: bool) -> Dictionary:
		if [id, whom] not in to: to.append([id, whom])
		if whom == "both": return {"at": Vector3.ZERO, "ids": ["p0", "p1"], "each": [here.p0.global_position, here.p1.global_position], "room": room[0]}
		return {"at": here[whom].global_position, "ids": [whom], "each": [here[whom].global_position], "room": room[0]} if here.has(whom) else {"at": Vector3.INF, "ids": []}
	acts.shake = func(gain: float) -> void: shaken.append(gain)
	acts.look = func(id: String, _at: Vector3, _whole: bool) -> void: looks.append(id)
	var told: Array = []
	var typed := {"at": 0.0, "end": 0.0}
	# Says a line as whoever types it does: its first letter comes after the wait line() asks for.
	var line := func(speaker: String, text: String) -> void:
		var read := TalkActions.take(text)
		var plan := TalkVoice.plan(speaker, read.text, "normal")
		typed.end = float(plan.length)
		typed.at = -acts.line(read.acts, speaker, plan, read.text, func() -> void: told.append(snappedf(typed.at, 0.01)))
	var type := func(until: float) -> void:
		while typed.at < until:
			acts.reached(typed.at)
			here.crab.advance(STEP, PackedVector3Array(), acts.reduced)
			typed.at += STEP
	line.call("p1", "Yours?")
	_same([typed.at, told.size()], [0.0, 1], "Nothing to wind up for: no wait, and it is heard at once")
	told.clear()
	var words := "MINE, I said so many times now. Off!"
	line.call("crab", "MINE, I said so many times now. <claw_snap> Off!")
	var due := TalkVoice.due(TalkVoice.plan("crab", words, "normal"), words, words.find("Off"))
	var lead: float = here.crab.lead(TalkActions.row("crab", "claw_snap"), here.p1.global_position)
	_same(typed.at, 0.0, "With words enough before it nobody waits")
	type.call(due - lead - STEP * 1.5)
	_check(not here.crab.acting(), "Not before it has to")
	type.call(due - STEP * 3.0)
	_check(here.crab.acting() and to == [["crab", "p1"]], "Then at whoever spoke before: %s" % [to])
	_check(heard.cues.is_empty() and told.is_empty(), "wound up as the word comes, and nobody jumps yet")
	type.call(due + STEP * 5.0)
	_same([heard.cues, told.size()], [["item_down_shell_1"], 1], "It lands on the word after its tag, and now they jump")
	_check(told[0] >= due - STEP * 3.0, "not before it: %s, %s" % [told, due])
	type.call(due + 3.0)
	_same([heard.cues, shaken], [["item_down_shell_1", "item_down_shell_1"], [0.5, 0.5]], "It is heard and felt as it lands")
	_check(here.p1._bonk_age < Spirit.BONK_DURATION and here.p1._bonk_away.x > 0.5, "and the pip it snaps at flinches, away from it")
	_check(here.p0._bonk_age >= Spirit.BONK_DURATION, "The other one does not")
	acts.stop()
	told.clear()
	heard.cues.clear()
	line.call("crab", "<claw_snap:both> BLEEP!")
	_check(typed.at < -0.6, "A first word waits for the wind up (%.2f)" % typed.at)
	type.call(-STEP * 3.0)
	_check(heard.cues.is_empty() and told.is_empty(), "with nothing heard")
	here.p1._bonk_age = Spirit.BONK_DURATION
	type.call(STEP * 5.0)
	_check(heard.cues.size() == 1 and told.size() == 1 and here.p0._bonk_age < Spirit.BONK_DURATION and here.p1._bonk_age >= Spirit.BONK_DURATION, "It lands on it, on the first of the two")
	type.call(1.0)
	_check(here.p1._bonk_age < Spirit.BONK_DURATION, "and then on the other")
	acts.stop()
	line.call("crab", "<claw_snap> BLEEP!")
	told.clear()
	acts.through()
	_check(told.size() == 1 and not here.crab.acting(), "Tapped through before it lands, the others still hear the line")
	acts.stop()
	# Close to somebody the cane stays by his chest.
	here.elder = Talker.new()
	root.add_child(here.elder)
	here.elder.setup("elder", 0.0)
	for each: Array in [[INF, "cane_point"], [0.8, "cane_point_near"]]:
		room[0] = each[0]
		acts.line(TalkActions.take("<cane_point:both> You.").acts, "elder")
		acts.reached(0.0)
		for _step in 20: here.elder.advance(STEP, PackedVector3Array(), false)
		_same(here.elder._clip, each[1], "With %.1f m ahead" % each[0])
		acts.stop()
	here.elder.free()
	here.erase("elder")
	room[0] = INF
	to.clear()
	line.call("p0", "Look. <crab:claw_shake> There. <nod>")
	acts.through()
	_check(not here.crab.acting() and not here.p0.acting(), "Tapped through, nothing is made up for")
	line.call("p0", "<crab:claw_shake> <hop> There.")
	acts.reached(0.02)
	_check(here.crab.acting() and here.p0.acting() and to[0] == ["crab", "p0"], "Somebody else does it to the speaker: %s" % [to])
	acts.stop()
	_check(not here.crab.acting() and not here.p0.acting() and "p0" in looks and "crab" not in looks, "Left or skipped, everyone stops")
	acts.reduced = true
	heard.cues.clear()
	here.p1._bonk_age = Spirit.BONK_DURATION
	line.call("crab", "<claw_snap> Off!")
	_same(typed.at, 0.0, "Reduce motion: no wait")
	acts.reached(0.02)
	for _step in 90: here.crab.advance(STEP, PackedVector3Array(), true)
	_check(heard.cues.is_empty() and here.p1._bonk_age >= Spirit.BONK_DURATION, "Reduce motion: no snap, no flinch, no sound")
	var looked: Array = []
	acts.glance = func(spot: String) -> void: looked.append(spot)
	line.call("crab", "<glance:lift> Off!")
	acts.reached(0.02)
	_same(looked, [], "Reduce motion: no look at a spot either")
	acts.reduced = false
	line.call("crab", "Over <claw_point:p1> <glance:lift> there.")
	acts.through()
	_same(looked, [], "A tap through leaves no time to look")
	line.call("crab", "<glance:lift> There.")
	acts.reached(0.02)
	acts.reached(1.0)
	_same(looked, ["lift"], "A glance looks once, at its word")
	acts.stop()
	line.call("elder", "<cane_tap> Hm.")
	acts.reached(0.02)
	_same(heard.cues, ["cane_tap"], "Somebody who is not here is only heard")
	acts.stop()
	for id: String in here: here[id].free()
	heard.free()

## One character's tags keep their order, a reaction leaves its action alone, and a hit left over tells the next line nothing.
func _turns() -> void:
	var here := {"crab": Talker.new(), "elder": Talker.new()}
	for id: String in here:
		root.add_child(here[id])
		here[id].setup(id, 0.0)
	var acts := TalkActs.new()
	var heard := Heard.new()
	acts.soundscape = heard
	acts.figure = func(id: String) -> Node3D: return here.get(id)
	var told: Array = []
	var now := {"at": 0.0}
	var hears := func() -> void:
		here.crab.feel("surprised", 1.0, false)
		told.append([here.crab.acting(), here.crab._clip])
	var line := func(speaker: String, text: String) -> void:
		told.clear()
		heard.cues.clear()
		var read := TalkActions.take(text)
		now.at = -acts.line(read.acts, speaker, TalkVoice.plan(speaker, read.text, "normal"), read.text, hears)
	var step := func() -> void:
		acts.reached(now.at)
		for id: String in here: here[id].advance(STEP, PackedVector3Array(), false)
		now.at += STEP
	var snap := ["item_down_shell_1", "item_down_shell_1"]
	var clack := ["crab_click", "crab_click", "crab_click"]
	for each: Array in [["<claw_clack> Bim. <claw_snap> Bom.", clack + snap], ["<claw_snap> Bim. <claw_clack> Bom.", snap + clack]]:
		line.call("crab", each[0])
		for _step in 240: step.call()
		_same(heard.cues, each[1], "Both land, in the order written: %s" % each[0])
		acts.stop()
	for each: Array in [["<crab:claw_snap> Bim.", snap], ["<crab:claw_clack> Bim.", clack]]:
		line.call("p0", each[0])
		for _step in 180: step.call()
		_same([told, heard.cues], [[[true, each[0].get_slice(":", 1).get_slice(">", 0)]], each[1]], "Hearing the line, it goes on with its action: %s" % each[0])
		acts.stop()
	line.call("crab", "<claw_snap> Bim.")
	while heard.cues.is_empty() and now.at < 3.0: step.call()
	line.call("p0", "<elder:cane_tap> Bom.")
	_check(now.at < 0.0 and here.crab.landing(), "A quick tap on: the last snap is still to land")
	for _step in 60: here.crab.advance(STEP, PackedVector3Array(), false)
	_same([heard.cues, told], [["item_down_shell_1"], []], "It lands, and the new line's listeners wait for their word")
	acts.reached(0.0)
	_same(told.size(), 1, "then hear it")
	acts.stop()
	# The snap winds up longer than the one word before it: the shake is seen first all the same.
	line.call("crab", "<claw_shake> Bim <claw_snap> bom.")
	var shook := 0.0
	for _step in 240:
		step.call()
		if here.crab._clip == "claw_shake": shook += STEP
	_check(shook >= TalkActions.SEEN - STEP, "One that lands nowhere is seen before the next (%.2f s)" % shook)
	_same(heard.cues, snap, "which still lands")
	acts.stop()
	for each: Array in [["panel", true], ["moment", true], ["panel", false]]: _on_the_plank(here, acts, heard, each[0], each[1], clack + snap if each[1] else clack)
	for id: String in here: here[id].free()
	heard.free()

## Two actions in a line said through the talk's own view, the first still to land as the last letter comes: the second has its
## turn after it, unless a tap brought the rest.
func _on_the_plank(here: Dictionary, acts: RefCounted, heard: Node, place: String, waits: bool, lands: Array) -> void:
	heard.cues.clear()
	var view: Control = TalkView.new()
	root.add_child(view)
	view.open(func() -> Control: return TalkSticker.new(), Button.new(), Button.new())
	view.acts = acts
	var read := TalkActions.take("<claw_clack> Bim. <claw_snap> Bom.")
	view.say({"place": place}, "crab", read.text, 1.0, Callable(), acts.line(read.acts, "crab", TalkVoice.plan("crab", read.text, "normal"), read.text))
	var out := false
	for step in 300:
		view._process(STEP)
		if not out and view._label.visible_characters > 0 and not waits: view.tapped()
		if view._out and not out:
			out = true
			_check(here.crab.landing() or not waits, "The words are out before the first one landed")
		here.crab.advance(STEP, PackedVector3Array(), false)
	_same([out, heard.cues], [true, lands], "%s: %s" % [place, "the second has its turn after the first" if waits else "a tap through does not make up for the second"])
	acts.stop()
	view.acts = null
	root.remove_child(view)
	view.free()

class Told extends RefCounted:
	var times: Array = []
	var words := 0
	var left := false
	func reached(at: float) -> void: times.append(at)
	func through() -> void: left = true
	func word() -> void: words += 1

## The panel says how far its letters are, all of them at the end, and that a tap brought the rest.
## A line with tags and no words: everybody named starts in turn, a tap or the end of the talk leaves nothing behind, and with
## Reduce motion only the faces change.
func _laugh() -> void:
	var order: Array[String] = ["p0", "p1", "crab", "otter", "keeper", "elder"]
	var here := {}
	for id: String in order:
		here[id] = Spirit.new() if id in ["p0", "p1"] else Talker.new()
		root.add_child(here[id])
		if here[id] is Talker: here[id].setup(id, 0.0)
		else: here[id].advance_motion(Vector3.ZERO, STEP, false)
	here.p0.position = Vector3(-2, 0, 2)
	here.p1.position = Vector3(2, 0, 2)
	var acts := TalkActs.new()
	var heard := Heard.new()
	acts.soundscape = heard
	acts.figure = func(id: String) -> Node3D: return here.get(id)
	var asked: Array = []
	acts.aimed = func(id: String, whom: String, _points: bool) -> Dictionary:
		if whom != "both": return {"at": Vector3.INF, "ids": []}
		asked.append(id)
		return {"at": Vector3(0, 0, 2), "ids": ["p0", "p1"], "each": [here.p0.position, here.p1.position], "room": INF}
	var text := " ".join(PackedStringArray(order.map(func(id: String) -> String: return "<%s:laugh>" % id)))
	var read := TalkActions.take(text)
	var view: Control = TalkView.new()
	root.add_child(view)
	view.open(func() -> Control: return TalkSticker.new(), Button.new(), Button.new())
	view.acts = acts
	var over := [0]
	view.go_on.connect(func() -> void: over[0] += 1)
	var began := {}
	var play := func(seconds: float, reduced: bool) -> void:
		acts.reduced = reduced
		var wait := acts.line(read.acts, "elder", TalkVoice.plan("elder", read.text, "joy"), read.text)
		view.say({"acts": read.acts, "lasts": 3.4, "place": "moment"}, "elder", read.text, 0.0, Callable(), maxf(wait, 0.4))
		began.clear()
		for step in ceili(seconds / STEP):
			view._process(STEP)
			for id: String in order:
				if here[id] is Talker: here[id].advance(STEP, PackedVector3Array(), reduced)
				else: here[id].advance_motion(Vector3.ZERO, STEP, reduced)
				if here[id].acting() and not began.has(id): began[id] = step * STEP
	play.call(2.0, false)
	_check(not view._out and over[0] == 0, "Nothing is out to be read, or tapped past by itself, while it lasts")
	acts.stop()
	heard.blips.clear()
	play.call(4.0, false)
	var times: Array = order.map(func(id: String) -> float: return float(began.get(id, -1.0)))
	_check(times[0] >= 0.3 and range(1, order.size()).all(func(at: int) -> bool: return times[at] > times[at - 1]), "They start in turn after a pause: %s" % [times])
	_check(asked.has("elder") and here.elder._aim == Vector3.INF, "Elder looks at both pips first")
	var voices: Array = heard.blips.map(func(blip: Array) -> String: return blip[0])
	_check(["orange", "blue", "crab", "otter", "keeper", "elder"].all(func(who: String) -> bool: return who in voices), "Each is heard in its own voice: %s" % [voices])
	_check(heard.blips[-1][1] < heard.blips[0][1] and heard.cues.has("item_up_shell_2"), "quieter as more join, and Elder's shell rattles")
	_same(over, [1], "and the talk goes on by itself, once")
	var normal := func() -> bool:
		return order.all(func(id: String) -> bool:
			var each: Node3D = here[id]
			if each is Talker: return not each.acting() and each._aim == Vector3.INF
			return not each.acting() and each.expression_target() == Look.NORMAL)
	acts.stop()
	for _step in 120:
		for id: String in order:
			if here[id] is Talker: here[id].advance(STEP, PackedVector3Array(), false)
			else: here[id].advance_motion(Vector3.ZERO, STEP, false)
	_check(normal.call() and order.all(func(id: String) -> bool: return not here[id] is Talker or (here[id]._clip == "idle" and here[id]._body.transform.is_equal_approx(Transform3D.IDENTITY))), "Faces and poses are back afterwards")
	play.call(1.0, false)
	_check(here.p0.acting() and here.p0.expression_target() == Look.GIGGLE, "The pips giggle")
	view.tapped()
	_same(over, [2], "A tap ends it early")
	_check(normal.call(), "and leaves nothing behind")
	heard.blips.clear()
	play.call(1.0, true)
	_check(here.p0.expression_target() == Look.GIGGLE and here.p0.upper_body.position.is_zero_approx() and heard.blips.is_empty(), "Reduce motion: the faces only")
	play.call(3.0, true)
	_check(order.all(func(id: String) -> bool: return not here[id] is Talker or here[id]._face.target == StringName(here[id]._meta.get("faces", {}).get("joy", "joy"))), "everyone's, Elder's too")
	acts.stop()
	_check(here.p0.expression_target() == Look.NORMAL, "which go with the talk")
	view.acts = null
	root.remove_child(view)
	view.free()
	for id: String in here: here[id].free()
	heard.free()

## Looking at the player carries over to a next line that asks for it again: no glance away in between.
func _watching() -> void:
	var pip: Node3D = Spirit.new()
	root.add_child(pip)
	pip.advance_motion(Vector3.ZERO, STEP, false)
	var acts := TalkActs.new()
	var looks: Array = []
	acts.figure = func(id: String) -> Node3D: return pip if id == "p0" else null
	acts.aimed = func(_id: String, _to: String, _points: bool) -> Dictionary: return {"at": Vector3(0, 0, 3), "ids": [], "each": [], "room": INF}
	acts.look = func(_id: String, at: Vector3, _whole: bool) -> void: looks.append(at != Vector3.INF)
	var asked: Array = [{"at": 0, "who": "p0", "do": "face_camera", "to": ""}]
	for each in 2:
		acts.line(asked, "p0")
		acts.reached(0.0)
	acts.line([], "p0")
	_same(looks, [true, true, false], "It looks, keeps looking, and looks away only when a line no longer asks")
	pip.free()

func _typing() -> void:
	var view: Control = TalkView.new()
	root.add_child(view)
	view.open(func() -> Control: return TalkSticker.new(), Button.new(), Button.new())
	var told := Told.new()
	view.acts = told
	var text := "Words that take a while."
	view.say({"place": "panel"}, "elder", text, 1.0, Callable())
	view._process(0.1)
	_check(told.times.all(func(at: float) -> bool: return at < 0.0) and view._label.visible_characters == 0, "Before 0 until the first letter")
	for _step in 200: view._process(0.05)
	var steady := range(1, told.times.size()).all(func(at: int) -> bool: return told.times[at] >= told.times[at - 1])
	_check(steady and told.times.back() == INF, "The time is told as it goes, to the end")
	_same(told.words, 5, "and every word once")
	var so_far := told.times.size()
	view._process(0.05)
	_same(told.times.slice(so_far), [INF], "and on after it, for whoever still waits their turn")
	view.say({"place": "panel"}, "elder", text, 1.0, Callable(), 1.0)
	view._process(0.9)
	_check(view._label.visible_characters == 0, "Words that wait for an action")
	view._process(0.3)
	_check(view._label.visible_characters > 0, "come right after it")
	told.times.clear()
	told.left = false
	view.say({"place": "panel"}, "elder", text, 1.0, Callable())
	view.tapped()
	_check(told.left and told.times.is_empty(), "A tap through is told as one")
	view.hold(true)
	view.say({"place": "panel"}, "elder", text, 1.0, Callable())
	for _step in 20: view._process(0.1)
	_check(told.times.is_empty(), "A pause tells nothing")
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
	_high_up()
	_glance()

## A look at a spot goes there while the words go on, and comes back to the view it left; a new line comes back at once.
func _glance() -> void:
	var shot: Node = TalkShot.new()
	var lens: Camera3D = TalkCamera.new()
	root.add_child(lens)
	var wide := TalkCamera.view(Vector3.ZERO, 0.0, 14.0, 3.0)
	lens.cut(wide)
	shot._lens = lens
	shot._wide = wide
	shot._view = wide
	shot.world = Node3D.new()
	root.add_child(shot.world)
	shot.glance(Vector3(6, 0, -2))
	_check(shot.there() and not lens.arrived() and shot._view.aim.x > 5.0, "It sets off for the spot, and the words need not wait")
	lens._process(5.0)
	for _step in 100: shot._process(0.05)
	_check(shot._view == wide, "Then back to the view it left")
	shot.glance(Vector3(6, 0, -2))
	shot.speak("nobody", false)
	_check(is_equal_approx(shot._view.aim.x, 0.0), "A new line does not stay looking away")
	lens.free()
	shot.world.free()
	shot.free()

## On a deck high over the level's lowest floor the camera goes straight to the speaker and back: never by way of what is under it.
func _high_up() -> void:
	var own := Camera3D.new()
	own.projection = Camera3D.PROJECTION_ORTHOGONAL
	own.size = 9.0
	root.add_child(own)
	own.look_at_from_position(Vector3(12, 34, 20), Vector3(0, 9, 0))
	var level := TalkCamera.of_ortho(own)
	var close := TalkCamera.view(Vector3(1, 9.8, 0), 10.0, 14.0, 2.5)
	var lens: Camera3D = TalkCamera.new()
	root.add_child(lens)
	lens.cut(level)
	lens.go(close, 1.0)
	var screen := root.get_visible_rect().size
	var moved := 0.0
	for corner: Vector2 in [Vector2.ZERO, Vector2(screen.x, 0), Vector2(0, screen.y), screen]:
		var ray := own.project_ray_normal(corner)
		var from := own.project_ray_origin(corner)
		var spot := from + ray * ((from.y - 9.0) / -ray.y)
		moved = maxf(moved, lens.unproject_position(spot).distance_to(corner) / screen.y)
	_check(moved < 0.015, "It takes over from the level's camera with nothing moving, the corners of the deck neither (%.1f%% of the screen)" % (moved * 100.0))
	lens.cut(level)
	for goal: Dictionary in [close, level]:
		lens.go(goal, 1.0)
		var off := 0.0
		for _step in 20:
			lens._process(0.05)
			off = maxf(off, absf(lens.now.aim.y - 9.8))
		_check(lens.arrived() and off < 0.01, "It looks at the deck all the way (%.2f m off)" % off)
	var off_axis: float = (lens.now.aim - own.position).cross(own.basis.z).length()
	_check(off_axis < 0.01 and is_equal_approx(lens.now.tall, own.size), "and ends on the level camera's own line, as wide as it (%.3f m off)" % off_axis)
	lens.free()
	own.free()

## No clip of a character goes farther ahead than its row says: then it is the "near" one, which stays closer.
func _reach() -> void:
	var measured: Array[String] = []
	for id: String in ["elder", "crab", "otter"]:
		var talker: Node3D = Talker.new()
		root.add_child(talker)
		talker.setup(id, 0.0)
		for action: String in TalkActions.table(id):
			var row := TalkActions.row(id, action)
			if not row.has("reach"): continue
			measured.append(id + " " + action)
			var far := _farthest(talker, row)
			_check(far <= float(row.reach), "%s %s goes %.2f m ahead, its row says %.2f" % [id, action, far, row.reach])
			var near := _farthest(talker, row.merged({"clip": row.near} if row.has("near") else {"room": 0.4}, true))
			_check(near < far - 0.3, "and close to somebody only %.2f" % near)
			_check(talker._body.transform.is_equal_approx(Transform3D.IDENTITY), "standing where it stood after it")
		talker.free()
	_check("crab point" in measured and "crab claw_point" in measured, "The crab's pointing claw is measured under both its names")

func _farthest(talker: Node3D, row: Dictionary) -> float:
	var most := 0.0
	talker.do_action(row, Vector3.INF, Callable(), false)
	while talker.acting():
		talker.advance(STEP, PackedVector3Array(), false)
		for mesh: MeshInstance3D in talker.find_children("*", "MeshInstance3D", true, false):
			if not mesh.is_visible_in_tree(): continue
			var box := mesh.global_transform * mesh.get_aabb()
			# A long thin thing's box is much bigger than it, turned: the ends of its own middle line are what counts.
			var own := mesh.get_aabb()
			var long := own.get_longest_axis()
			for end: float in [-0.5, 0.5]: most = maxf(most, minf(box.end.z, (mesh.global_transform * (own.get_center() + long * own.size.length() * end)).z))
	return most

## A pip goes round a pad's winch too, and can still stand in the middle of the pad.
func _goes_round_winches() -> void:
	for style: String in ["crank", "crank_board", "plate_crank", "board"]:
		var holder := Node3D.new()
		root.add_child(holder)
		var pad: RefCounted = Pad.build(style, Vector3(3, 1, 2), 0.2, holder)
		if style == "crank": pad.face(Vector3(5, 1, 2))
		var winches: Array = pad.winches()
		_same(winches.size(), 0 if style == "board" else 1, "%s has its winch to go round" % style)
		for winch: Array in winches:
			var room: float = winch[1] + GoesRound.PIP
			_check(winch[1] > 0.05 and Vector2(winch[0].x - 3.0, winch[0].z - 2.0).length() > room, "%s: the middle of the pad is free (%s)" % [style, winch])
			var drawn: Vector3 = winch[0] + Vector3(0, 0, -2)
			var target := drawn
			var least := INF
			for step in 240:
				target.z = minf(target.z + 0.03, winch[0].z + 1.5)
				drawn = GoesRound.past(drawn, drawn.lerp(target, 14.0 / 60.0), target, winches, 1.0 / 60.0, func(_spot: Vector3) -> bool: return true)
				least = minf(least, Vector2(drawn.x - winch[0].x, drawn.z - winch[0].z).length())
			_check(least > room - 0.01 and drawn.distance_to(target) < 0.01, "%s: a pip walks past it, never through (%.2f m)" % [style, least])
		holder.free()

## A bell's posts are gone round too, and leave a pip on either half, or between them, where the level has it.
func _goes_round_posts() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var goal: RefCounted = Goal.build("bell", Vector3(3, 1, 2), 0.45, holder)
	var posts: Array = goal.posts()
	_same(posts.size(), 2, "A bell has two posts to go round")
	var anywhere := func(_spot: Vector3) -> bool: return true
	for post: Array in posts:
		var drawn: Vector3 = post[0] + Vector3(0, 0, 2)
		var target := drawn
		var least := INF
		for step in 240:
			target.z = maxf(target.z - 0.03, post[0].z - 2.0)
			drawn = GoesRound.past(drawn, drawn.lerp(target, 14.0 / 60.0), target, posts, 1.0 / 60.0, anywhere)
			least = minf(least, Vector2(drawn.x - post[0].x, drawn.z - post[0].z).length())
		_check(least > 0.3 and drawn.distance_to(target) < 0.01, "A pip walks past a post, never through (%.2f m)" % least)
	for place: Vector3 in [goal.pads.p0.at, goal.pads.p1.at, Vector3.ZERO]:
		var target: Vector3 = goal.root.position + Vector3(place.x, 0, place.z)
		for from: Vector3 in [Vector3(0, 0, 2), Vector3(-2, 0, 0.3), Vector3(2, 0, 0.3), Vector3(0, 0, -2)]:
			var drawn := target + from
			for step in 300: drawn = GoesRound.past(drawn, drawn.lerp(target, 14.0 / 60.0), target, posts, 1.0 / 60.0, anywhere)
			_check(drawn.distance_to(target) < 0.01, "It gets to its place at the bell (%s from %s, %s)" % [place, from, drawn])
	holder.free()

## A character a film left on the way somewhere stands until the talk looks at it, then goes, once.
func _sets_off() -> void:
	var talker := Talker.new()
	root.add_child(talker)
	talker.setup("otter", 0.0)
	talker.looked_at()
	_check(not talker.walking(), "Looked at with nowhere to go it stands")
	talker.sets_off = [Vector3(1, 0, 0), 0.6]
	_check(not talker.walking(), "It waits to be looked at")
	talker.looked_at()
	_check(talker.walking() and talker.sets_off.is_empty(), "then it goes")
	talker.free()

## A pip who walks at a character goes round it and is never drawn in it, on the side with floor, and the character stays put.
func _goes_round() -> void:
	for id: String in Cast.WHO:
		if Cast.PIP_VOICES.has(id): continue
		var talker := Talker.new()
		root.add_child(talker)
		talker.position = Vector3(3, 1, 2)
		talker.setup(id, 0.0)
		var room: float = talker.body() + GoesRound.PIP
		_check(talker.body() > 0.2, "%s takes up room" % id)
		for south: bool in [true, false]:
			var floored := func(spot: Vector3) -> bool: return spot.z > 1.9 if south else spot.z < 2.1
			var drawn := Vector3(1, 1, 2)
			var target := drawn
			var least := INF
			var quickest := 0.0
			for step in 240:
				target.x = minf(target.x + 0.03, 5.0)
				var next := GoesRound.past(drawn, drawn.lerp(target, 14.0 / 60.0), target, [[talker.position, talker.body()]], 1.0 / 60.0, floored)
				quickest = maxf(quickest, next.distance_to(drawn))
				drawn = next
				least = minf(least, drawn.distance_to(talker.position))
				_check(absf(drawn.z - 2.0) < 0.1 or (drawn.z > 2.0) == south, "It goes round on the side with floor")
			_check(least > room - 0.01, "%s: a pip walks past, never through (%.2f m)" % [id, least])
			_check(quickest < 0.08, "with no jump (%.2f m)" % quickest)
			_check(drawn.distance_to(target) < 0.01, "%s: and is where it should be after (%s)" % [id, drawn])
		var inside := Vector3(2.9, 1, 2)
		var stood := Vector3(1, 1, 2)
		for step in 120: stood = GoesRound.past(stood, stood.lerp(inside, 14.0 / 60.0), inside, [[talker.position, talker.body()]], 1.0 / 60.0, func(_spot: Vector3) -> bool: return true)
		_check(absf(stood.distance_to(talker.position) - room) < 0.01, "%s: one who stops there stops at it" % id)
		_same(GoesRound.past(Vector3(1, 4, 2), Vector3(3, 4, 2), Vector3(3, 4, 2), [[talker.position, talker.body()]], 1.0 / 60.0, func(_spot: Vector3) -> bool: return true), Vector3(3, 4, 2), "A pip a floor up walks on")
		_check(talker.position == Vector3(3, 1, 2), "%s stands where it stood" % id)
		talker.free()

## From one clip to any other, begun part way in, no part of a character is flung round for a frame.
func _changes_clip() -> void:
	for id: String in Cast.WHO:
		if Cast.PIP_VOICES.has(id): continue
		var talker := Talker.new()
		root.add_child(talker)
		talker.setup(id, 0.0)
		var clips: PackedStringArray = talker._player.get_animation_list()
		var most := 0.0
		var where := ""
		for from: String in clips:
			for to: String in clips:
				if from == to or not talker._meta.clips.has(from) or not talker._meta.clips.has(to): continue
				talker.act([from], 0.4)
				for _step in 24: talker.advance(1.0 / 60.0, PackedVector3Array(), false)
				talker.act([to], 0.4)
				var was: Array = talker._moved.map(func(part: Node3D) -> Quaternion: return part.quaternion.normalized())
				for _step in 16:
					talker.advance(1.0 / 60.0, PackedVector3Array(), false)
					for index in was.size():
						var turn: Quaternion = talker._moved[index].quaternion.normalized()
						var by := rad_to_deg(turn.angle_to(was[index]))
						if by > most:
							most = by
							where = "%s, %s to %s" % [talker._moved[index].name, from, to]
						was[index] = turn
		_check(most < 40.0, "%s: no part turns %.0f degrees in a frame (%s)" % [id, most, where])
		talker.free()

## A sticker holds what its character holds, and every set of drawings has what the first one has.
func _drawings() -> void:
	var otter := Talker.new()
	root.add_child(otter)
	otter.setup("otter", 0.0)
	_check(Cast.drawn_as("otter", null) == "otter" and Cast.drawn_as("otter", otter) == "otter", "Empty paws by itself, and the plain set")
	otter.show_parts({"Parcel": true})
	_check(Cast.drawn_as("otter", otter) == "otter_parcel", "and while it holds something the other")
	otter.free()
	var crab := Talker.new()
	root.add_child(crab)
	crab.setup("crab", 0.0)
	var sticker := TalkSticker.new()
	root.add_child(sticker)
	sticker.reduced = true
	sticker.figure = func(_id: String) -> Node3D: return crab
	sticker.show_speaker("crab", "normal")
	var eyes: Array = []
	for clip: String in ["idle", "float"]:
		crab.rest(clip, false)
		sticker._draw_now()
		eyes.append(sticker._pictures[0].texture == sticker._drawn("crab", "shut", 0))
	_same(eyes, [false, true], "One who sleeps has its eyes shut on its sticker too")
	sticker.free()
	crab.free()
	for id: String in Cast.WHO:
		if Cast.PIP_VOICES.has(id): continue
		for drawn: String in Cast.drawings(id):
			for file: String in ResourceLoader.list_directory("res://assets/talk/" + id): _check(ResourceLoader.exists("res://assets/talk/%s/%s" % [drawn, file]), "%s has %s" % [drawn, file])

## What drips off a wet character stays where it fell and dries away; nothing of it goes along (kit/wet.gd).
func _drips() -> void:
	var otter := Talker.new()
	root.add_child(otter)
	otter.setup("otter", 0.0)
	var wet: Node3D = otter.get_node("Wet")
	var walk: RefCounted = wet.get_children().filter(func(node: Node) -> bool: return node.has_meta(TrailKit.WALK_META))[0].get_meta(TrailKit.WALK_META)
	var nodes := wet.find_children("*", "", true, false).size()
	var spots := func() -> Array: return walk.live_marks().map(func(mark: Array) -> Vector3: return mark[0])
	var step := func(by: Vector3, frames: int) -> void:
		for _frame in frames:
			otter.position += by
			otter.advance(1.0 / 30.0, PackedVector3Array(), false)
	# Land up to x 2, then water.
	var land := Node3D.new()
	root.add_child(land)
	ContactShadows.ground(land, Rect2(-1, -1, 3, 2), 0.0, false)
	var runs: Array = []
	step.call(Vector3.RIGHT, 1)
	for _run in 2:
		otter.position = Vector3.ZERO
		step.call(Vector3.ZERO, 1)
		_check(spots.call().is_empty(), "Put somewhere else, it leaves no spots from before")
		step.call(Vector3(0.04, 0, 0), 45)
		runs.append(spots.call())
	_check(runs[0].size() >= 5 and runs[0] == runs[1], "The same way leaves the same spots (%d)" % runs[0].size())
	step.call(Vector3(0.04, 0, 0), 45)
	var after: Array = spots.call()
	_check(after.slice(0, runs[1].size()) == runs[1], "Walking on, the spots stay where they are")
	_check(after.all(func(at: Vector3) -> bool: return at.x < 2.0 and absf(at.z) < 0.3 and at.y > 0.0 and at.y < 0.05), "All on the floor it walked on, none over water")
	_check(wet.find_children("*", "", true, false).size() == nodes, "Nothing is made as it drips")
	step.call(Vector3.ZERO, 240)
	_check(spots.call().is_empty(), "They dry away")
	otter.position = Vector3.ZERO
	step.call(Vector3.ZERO, 120)
	var stood: Array = spots.call()
	_check(stood.size() >= 3 and stood.all(func(at: Vector3) -> bool: return Vector2(at.x, at.z).length() < 0.3), "Standing, it makes a patch round its feet")
	step.call(Vector3(0.04, 0, 0), 30)
	_check(spots.call().slice(0, stood.size()) == stood, "that stays behind when it goes")
	otter.free()
	land.free()

## How far ahead nobody stands: straight on, from one to another, and not counting whoever is behind or off to a side.
func _room() -> void:
	var at := Vector3(2, 0, 0)
	for each: Array in [
			[[Vector3(2, 0, 3)], [Vector3(2, 0, 3)], 3.0 - Room.BODY, "Whoever it is at"],
			[[Vector3(2, 0, 3)], [Vector3(2, 0, 3), Vector3(2.2, 0, 1.2)], Vector2(0.2, 1.2).length() - Room.BODY, "Somebody in between"],
			[[Vector3(2, 0, 3)], [Vector3(4, 0, 0.5), Vector3(2, 0, -1)], INF, "Beside and behind"],
			[[Vector3(0, 0, 2), Vector3(4, 0, 2)], [Vector3(2, 0, 1)], 1.0 - Room.BODY, "In the way from one to the other"],
			[[Vector3(0, 0, 2), Vector3(4, 0, 2)], [Vector3(2, 0, -1)], INF, "Never the long way round"]]:
		var free := Room.ahead(at, each[0], each[1])
		_check(is_equal_approx(free, each[2]) or free == each[2], "%s: %.2f, not %.2f" % [each[3], free, each[2]])

## A pip leans at somebody, or at a spot with somebody behind it, no farther than there is room for its head.
func _leans() -> void:
	var pip: Node3D = Spirit.new()
	root.add_child(pip)
	var acts := TalkActs.new()
	acts.figure = func(id: String) -> Node3D: return pip if id == "p0" else null
	var there := {}
	acts.aimed = func(_id: String, _to: String, _points: bool) -> Dictionary: return {"at": Vector3(0, 0, 1), "ids": ["p1"], "each": [Vector3(0, 0, 1)]}.merged(there)
	var ahead := func() -> float:
		acts.line(TalkActions.take("<lean_in> You.").acts, "p0")
		acts.reached(0.0)
		var most := 0.0
		while pip.acting():
			pip.advance_motion(Vector3.ZERO, STEP, false)
			most = maxf(most, (pip.upper_body.transform * pip.head.position).z)
		acts.stop()
		return most
	pip.advance_motion(Vector3.ZERO, STEP, false)
	var rest: float = (pip.upper_body.transform * pip.head.position).z
	var free: float = ahead.call() - rest
	_check(free > 0.15, "With nobody close it leans all the way (%.2f m)" % free)
	for apart: float in [1.0, 0.9, 0.8, 0.7]:
		there.room = apart - Room.BODY
		var went: float = ahead.call() - rest
		_check(went <= free + 0.001 and went <= maxf(apart - 0.7, 0.0) + 0.01, "%.1f m apart the heads stay clear of each other (%.2f m)" % [apart, went])
	there.merge({"room": 0.1, "bodies": INF}, true)
	_check(absf(ahead.call() - rest - free) < 0.02, "What it leans on is not in its way")
	pip.free()

## Whoever says the line bobs with its words, nobody else, and nobody with Reduce motion.
func _bobs() -> void:
	var here := {"elder": Talker.new(), "p0": Spirit.new(), "p1": Spirit.new()}
	for id: String in here: root.add_child(here[id])
	here.elder.setup("elder", 0.0)
	var acts := TalkActs.new()
	acts.figure = func(id: String) -> Node3D: return here.get(id)
	var tall := func(id: String) -> float: return here[id]._body.scale.y if id == "elder" else here[id].upper_body.scale.y
	for each: Array in [["p0", false, ["p0"]], ["both", false, ["p0", "p1"]], ["elder", false, ["elder"]], ["elder", true, []], ["p0", true, []]]:
		acts.reduced = each[1]
		acts.line([], each[0])
		acts.word()
		var most := {}
		for step in 20:
			for id: String in here:
				if id == "elder": here[id].advance(STEP, PackedVector3Array(), each[1])
				else: here[id].advance_motion(Vector3.ZERO, STEP, each[1])
				most[id] = maxf(most.get(id, 0.0), tall.call(id))
		_same(here.keys().filter(func(id: String) -> bool: return most[id] > 1.03), here.keys().filter(func(id: String) -> bool: return id in each[2]), "%s says a word%s" % [each[0], ", still" if each[1] else ""])
		_check(here.elder._body.transform.is_equal_approx(Transform3D.IDENTITY), "and stands as before after it")
		acts.stop()
	for id: String in here: here[id].free()

## Whoever talks without being there is heard out of the thing that has their voice, and only then.
func _voices() -> void:
	var here := {}
	var acts := TalkActs.new()
	acts.figure = func(id: String) -> Node3D: return here.get(id)
	var thing := Node3D.new()
	root.add_child(thing)
	var voice := VoiceBox.new()
	root.add_child(voice)
	voice.setup("elder", thing, Vector3.ZERO)
	var heard := func(who: String) -> bool:
		acts.line([], who)
		acts.word()
		voice._process(VoiceBox.RATTLE * 0.5)
		var moved := not thing.transform.is_equal_approx(Transform3D.IDENTITY)
		voice._process(VoiceBox.FLIES)
		_check(thing.transform.is_equal_approx(Transform3D.IDENTITY), "The thing is still again after the word")
		acts.stop()
		return moved
	_same([heard.call("elder"), heard.call("p0")], [true, false], "Whose words come out of it")
	here.elder = Talker.new()
	root.add_child(here.elder)
	here.elder.setup("elder", 0.0)
	_same(heard.call("elder"), false, "Nor theirs once they are here")
	for node: Node in [voice, thing, here.elder]: node.free()

func _same(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s: %s, not %s" % [label, actual, expected])

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
