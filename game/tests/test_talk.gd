extends SceneTree
## A talk as data, with no screen: a story script's level read as it is (services/talk_script.gd), the words each personality
## says, when its cues come up (services/talk_cues.gd), one long talk walked and skipped (services/talk_run.gd), the voice that
## goes with the letters (services/talk_voice.gd) and what a recorded turn keeps of it (services/talk_notes.gd).
const TalkScript = preload("res://services/talk_script.gd")
const TalkCues = preload("res://services/talk_cues.gd")
const TalkRun = preload("res://services/talk_run.gd")
const TalkVoice = preload("res://services/talk_voice.gd")
const TalkNotes = preload("res://services/talk_notes.gd")
const Personality = preload("res://services/personality.gd")
const Registry = preload("res://services/chapter_registry.gd")
const LevelTalk = preload("res://presentation/level_talk.gd")
const Bubble = preload("res://presentation/talk/talk_bubble.gd")
const Cast = preload("res://presentation/talk/talk_cast.gd")
const Talker = preload("res://presentation/kit/talker.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const FIXTURES := "res://tests/fixtures/talk/"
var checks := 0
var failures := 0
var file := "user://talk-test-%s" % Crypto.new().generate_random_bytes(8).hex_encode()

func _initialize() -> void:
	_script()
	_spoken()
	_cues()
	_long()
	_voice()
	_notes()
	_noises()
	_taps()
	_holder()
	_looks()
	_shipped()
	for end: String in ["-seen.json", "-notes.json"]:
		if FileAccess.file_exists(file + end): DirAccess.remove_absolute(file + end)
	print("TALK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _level() -> Dictionary:
	return TalkScript.read(FIXTURES + "first_steps.json")

func _script() -> void:
	var lines: Array = TalkCues.of(_level())
	var cues := TalkCues.new()
	cues.setup(lines)
	_same(TalkScript.cue("open"), {"on": "open"}, "open is the level's")
	_same(TalkScript.cue("open:two"), {"on": "stage_open", "stage": "two"}, "open:<stage> is a stage's")
	_same(TalkScript.cue("item_placed:pot"), {"on": "rests:pot"}, "item_placed is the item at rest there")
	_same(TalkScript.cue("item_taken:seed"), {"on": "item_taken:seed"}, "Any event of the simulation is a trigger by its own name")
	_same(cues.held("open"), ["open"] as Array[String], "The opening holds the level")
	_same(cues.held("stage_done", "a-little-lift"), ["stage_done:a-little-lift"] as Array[String], "So does the end of a stage")
	_same(cues.held("stage_done", "a-place-to-grow"), [] as Array[String], "of that stage alone")
	var spot: Dictionary = cues.talk("first_near_the_plate")[0]
	_same([spot.on, spot.at, spot.then.size(), TalkCues.full(spot)], ["spot", [-300.0, -130.0], 1, false], "The level's file says where a script's own trigger is, and its other bubble follows")
	var opening: Array = cues.talk("open")
	_check(opening.all(func(line: Dictionary) -> bool: return TalkCues.full(line)), "Every line of a held talk is part of it")
	_same(opening[1].replies.size(), 3, "The answers stand by the line they answer")
	_check(opening.any(func(line: Dictionary) -> bool: return line.has("picture")), "A picture is a beat between lines")
	var drawn := TalkScript.lines({"scenes": [{"trigger": "open", "lines": [{"picture": "He runs.", "kind": "film", "look": "run"}, {"picture": "Nobody draws it yet."}]}]})
	_same(drawn.map(func(line: Dictionary) -> Dictionary: return line.picture), [{"kind": "film", "look": "run"}, {"kind": "", "look": ""}], "It says who draws it and which one it is, never its words")

func _spoken() -> void:
	var cues := TalkCues.new()
	cues.setup(TalkCues.of(_level()))
	var raw: Array = cues.talk("open")
	var said := func(orange: String, blue: String) -> Array: return TalkCues.pages(TalkScript.spoken(raw, {"orange": orange, "blue": blue}))
	var lines: Array = said.call("calm", "curious")
	_same(lines[1].text, "Placeholder two, a second page.", "A page is a tap")
	var replies: Array = lines[2].replies
	_same([replies[0].text, replies[2].text], ["Placeholder left", "Placeholder fine"], "The buttons are in the player's own way of talking")
	_same(replies[0].then.map(func(line: Dictionary) -> String: return line.text), ["Placeholder left", "Placeholder. Why left?"], "What was picked is said, then what it leads to, in the other's way")
	var picked := func(list: Array) -> Array: return list.filter(func(line: Dictionary) -> bool: return line.get("picked", false)).map(func(line: Dictionary) -> String: return line.text)
	_same([picked.call(said.call("calm", "cheery")), picked.call(said.call("calm", "grumbly"))], [["Placeholder A"], ["Placeholder D"]], "The other pip picks its own answer, one for each personality")
	_check(said.call("calm", "").size() == lines.size(), "A friend whose personality is not known still talks")
	_same(var_to_str(said.call("calm", "curious")), var_to_str(lines), "The same talk always comes out the same")
	_same(var_to_str(raw), var_to_str(cues.talk("open")), "Saying it changes nothing in the script")
	_same([Personality.own({}), Personality.own({"personality": "grumbly"}), Personality.own({"personality": "x"})], ["cheery", "grumbly", "cheery"], "The player's own personality is a setting")

func _state(more: Dictionary = {}) -> Dictionary:
	return {"stage_id": "a-little-lift", "turn_number": 1, "active_slot": "p0", "players": {"p0": {"x": 0, "z": 0, "surface_id": "near"}}, "events": []}.merged(more, true)

func _cues() -> void:
	var cues := TalkCues.new()
	var up: Array = []
	cues.line_due.connect(func(line: Dictionary) -> void: up.append(line.talk))
	cues.talk_due.connect(func(id: String) -> void: up.append("held " + id))
	cues.setup(TalkCues.of(_level()) + [{"id": "hint", "on": "walked", "text": "x"}] + TalkScript.lines({"scenes": [{"trigger": "item_taken:lamp", "lines": [{"speaker": "elder", "place": "panel", "text": ["a", "b"]}, {"speaker": "elder", "place": "panel", "text": ["c"]}]}]}))
	cues.story_only = true
	cues.turn_began(_state())
	cues.step(_state())
	cues.step(_state({"players": {"p0": {"x": -200, "z": -130, "surface_id": "near"}}}))
	_same(up, [], "Nothing comes up on the way, and a hint not while the friend's turn is watched")
	cues.step(_state({"players": {"p0": {"x": -240, "z": -130, "surface_id": "near"}}}))
	cues.step(_state({"players": {"p0": {"x": -240, "z": -130, "surface_id": "near"}}}))
	_same(up, ["first_near_the_plate"], "A place speaks once, as the pip comes near")
	cues.again("first_near_the_plate")
	cues.step(_state({"players": {"p0": {"x": -300, "z": -130, "surface_id": "near"}}}))
	_same(up.size(), 2, "A retried turn meets it again")
	cues.step(_state({"events": ["item_taken:lamp"]}))
	cues.step(_state({"events": ["item_taken:lamp"]}))
	_same(up.slice(2), ["held item_taken:lamp"], "A talk that holds the level is due once, whole")
	cues.turn_began(_state({"stage_id": "a-place-to-grow"}))
	_same(up.slice(3), ["turn:a-place-to-grow"], "A stage's first turn speaks")
	var hint := [{"id": "late", "on": "still", "after": 0.1, "before": "walked", "talk": "late", "text": "x"}]
	cues.setup(hint)
	cues.turn_began(_state())
	cues.step(_state())
	cues.step(_state({"players": {"p0": {"x": 100, "z": 0, "surface_id": "near"}}}))
	var did: Array = cues.waited_seen()
	_same(did, ["walked"], "What makes a hint pointless is known")
	cues.setup(hint)
	cues._seen = {}
	cues.goes_on(_state(), did)
	up.clear()
	for _tick in 10: cues.step(_state())
	_same(up, [], "and no such hint comes up when the turn is gone on with")

## The longest talks are about fifty lines.
func _long() -> void:
	var lines: Array = []
	for index in 60: lines.append({"speaker": "elder", "mood": "normal", "place": "panel", "text": ["Placeholder number %d, about as long as a line gets to be." % index]})
	lines.insert(30, {"choice": "orange", "options": [{"text": "One", "leads_to": [{"speaker": "blue", "mood": "joy", "place": "panel", "text": ["Fine."]}]}, {"text": "Two", "leads_to": []}]})
	var talk: Array = TalkCues.pages(TalkScript.spoken(TalkScript.lines({"scenes": [{"trigger": "done", "lines": lines}]}), {"orange": "calm", "blue": "curious"}))
	var run := TalkRun.new()
	run.seen.path = file + "-seen.json"
	var up: Array = []
	var over: Array = []
	run.line_up.connect(func(line: Dictionary, _replies: Array) -> void: up.append(line.text))
	run.ended.connect(func(_leaves: bool, _answers: Dictionary) -> void: over.append(1))
	run.start("long", talk)
	for _tap in 200:
		if not run.running: break
		if run.replies().is_empty(): run.go_on()
		else: run.reply(0)
	_same([up.size(), over.size(), run.due("long")], [62, 1, false], "Sixty lines and a question play to the end")
	run.start("skipped", talk)
	run.go_on()
	run.skip()
	_same([over.size(), run.running, run.due("skipped")], [2, false, false], "One tap skips all of it")
	run.start("left", talk)
	run.go_on()
	run.abandon()
	_check(run.due("left"), "Left in the middle it is still to come")
	run.start("asked", talk, true)
	run.skip()
	_check(run.due("asked"), "Asked for again, nothing is written")

func _voice() -> void:
	var text := "Placeholder three. Which way is it?"
	var plan := TalkVoice.plan("elder", text)
	_same(var_to_str(plan), var_to_str(TalkVoice.plan("elder", text)), "A line always sounds the same")
	_same(plan.marks.size(), 6, "Every word has its start")
	var before := -1.0
	var rising := true
	for blip: Array in plan.blips:
		rising = rising and float(blip[0]) > before and int(blip[1]) < 10
		before = blip[0]
	_check(rising and plan.blips.size() > 6 and before < plan.length, "Its hits come one after another inside its length")
	_check(plan.blips[-1][2] > TalkVoice.plan("elder", text.replace("?", ".")).blips[-1][2], "A question ends higher")
	var letters := 0
	var steady := true
	for tick in range(0, 400):
		var now := TalkVoice.shown(plan, text, tick / 60.0)
		steady = steady and now >= letters and now <= text.length()
		letters = now
	_check(steady and letters == text.length() and TalkVoice.shown(plan, text, 0.0) == 0, "The letters come up with the words and never go back")
	_same([TalkVoice.speech("ship", {}), TalkVoice.speech("oh", {"oh": "23"})], [["sh", "ih", "p"] as Array[String], ["ow"] as Array[String]], "A word can bring its own sounds")
	_check(TalkVoice.plan("card", "Placeholder.").blips.is_empty() and TalkVoice.plan("card", "Placeholder.").length > 0.0, "Without a voice the letters still come up")
	for who: String in TalkVoice.VOICES:
		_check(range(int(TalkVoice.VOICES[who].hits)).all(func(index: int) -> bool: return ResourceLoader.exists(TalkVoice.clip_path(who, index))), "%s has every hit" % who)

func _notes() -> void:
	var notes := TalkNotes.new(file + "-notes.json")
	var hash_ := "ab".repeat(32)
	var note := {"tempers": {"p0": "", "p1": "calm"}, "me": "p1", "said": [[12, "item_taken:seed"]]}
	_same(notes.of(hash_), {}, "An old recording has no note")
	notes.keep(hash_, note)
	notes.keep(hash_, {"tempers": {"p0": "cheery"}, "me": "p0", "said": [[1, "x"]]})
	var kept := TalkNotes.new(file + "-notes.json").of(hash_)
	_same([kept.me, kept.tempers.p1, int(kept.said[0][0])], ["p1", "calm", 12], "A turn keeps the way it talked")
	notes.keep("cd".repeat(32), {"tempers": {}, "me": "p0", "said": []})
	_same(notes.of("cd".repeat(32)), {}, "A turn nobody talked over keeps nothing")

func _noises() -> void:
	var level := {"scenes": [{"trigger": "open", "lines": [{"speaker": "elder", "mood": "normal", "place": "panel", "text": ["*CLONK*"]}, {"speaker": "elder", "place": "panel", "text": ["Hm.", "Hm!"], "cue": "tick"}, {"speaker": "elder", "place": "panel", "text": ["A *star* in it."]}]}]}
	var lines := TalkCues.pages(TalkScript.spoken(TalkScript.lines(level), {}))
	_same(lines.map(func(line: Dictionary) -> String: return str(line.get("cue", ""))), ["talk_clonk", "tick", "", ""], "A line can be a sound")
	_check(TalkVoice.silent().blips.is_empty() and TalkVoice.silent().length == 0.0, "with no voice over it")

## Elder Cane's cane is heard on each tap of his foot as he thinks, on a short line too, and never with the taps held still.
func _taps() -> void:
	var elder := Talker.new()
	elder.setup("elder", 0.0)
	var heard: Array = []
	elder.tapped.connect(func(cue: String) -> void: heard.append([cue, snappedf(elder._age, 0.1)]))
	var act := func(mood: String, reduced: bool) -> Array:
		heard.clear()
		elder.say(mood, 0.4)
		for _tick in 150: elder.advance(1.0 / 30.0, PackedVector3Array(), reduced)
		return heard.duplicate(true)
	_same(act.call("thinking", false), [["cane_tap", 1.5], ["cane_tap", 2.0], ["cane_tap", 2.5]], "Three taps, each as the foot lands")
	_same(act.call("thinking", true), [], "None under Reduce motion")
	_same(act.call("sad", false), [], "None in another mood")
	_check(SoundCues.CUES.has("cane_tap"), "The tap has a sound")
	elder.free()

## A screen as far as who is who goes: the phone of the player with `slot`, in a room.
class Phone extends Node:
	var online_session: Variant = {}
	var journey: RefCounted
	var settings := {"personality": Personality.GRUMBLY}
class Turns extends RefCounted:
	var slot := ""
	func open_turns() -> Dictionary: return {"player_slot": slot}

## Whoever holds the phone says the script's orange lines, in their own personality, and picks its answers, in either pip;
## in a talk whose picture fixes who is who the pips keep their own, and an answer that is the other's is picked by itself.
func _holder() -> void:
	var source := TalkScript.lines({"scenes": [{"trigger": "open", "lines": [{"speaker": "orange", "place": "panel", "variants": {"grumbly": ["Hmph."], "calm": ["Hm."]}}, {"choice": "orange", "options": [{"text": "A"}, {"text": "B"}]}, {"speaker": "blue", "place": "panel", "text": ["Oh."]}]}]})
	for slot: String in ["p0", "p1"]:
		var phone := Phone.new()
		phone.journey = Turns.new()
		phone.journey.slot = slot
		var talk := LevelTalk.new(phone)
		var other := "p1" if slot == "p0" else "p0"
		var told := func() -> Array: return talk._spoken(source).map(func(line: Dictionary) -> Array: return [talk.who(line.speaker), line.text, line.has("replies")])
		talk._cast()
		_same(told.call(), [[slot, "Hmph.", true], [other, "Oh.", false]], "On %s's phone they are orange and answer" % slot)
		talk._fixed = true
		var fixed: Array = told.call()
		_same([fixed[0], fixed.back()], [["p0", "Hmph." if slot == "p0" else "Hm.", slot == "p0"], ["p1", "Oh.", false]], "In a fixed talk on %s's phone orange is the orange pip" % slot)
		_same(fixed.size(), 2 if slot == "p0" else 3, "and its answer is asked only on its own phone")
		phone.free()

func _looks() -> void:
	_same(Cast.TEMPERS.keys(), Personality.LIST, "Every personality has its own face and pose")
	_same([Cast.stance("normal", Personality.GRUMBLY).face, Cast.stance("joy", Personality.GRUMBLY).face, Cast.stance("normal", "").face], [Cast.TEMPERS.grumbly.face, Cast.FACES.joy, Cast.Look.NORMAL], "It shows while the pip feels nothing else")
	var inside := Rect2(10, 10, 1580, 700)
	var spot := Rect2(700, 60, 200, 60)
	_same(Bubble._clear(spot, [Rect2(0, 0, 100, 50)], inside), spot, "A bubble with nothing in its way stays over its speaker")
	var taken := [Rect2(600, 0, 400, 100), Rect2(650, 100, 300, 40)]
	var moved: Rect2 = Bubble._clear(spot, taken, inside)
	_check(inside.encloses(moved) and not taken.any(func(each: Rect2) -> bool: return each.intersects(moved)), "It steps off the clock and a friend's chat (%s)" % moved)
	_same(Bubble._clear(spot, [Rect2(0, 0, 1600, 720)], inside), spot, "With no room anywhere it stays on its speaker")

## Until the words are final no level of the game talks, and none of them is in the game's files.
func _shipped() -> void:
	_check(not LevelTalk.ON, "Talks are off")
	for key: String in Registry.keys():
		_same(Registry.talk(key), "", "%s has no words in the game yet" % key)

func _same(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s: %s, not %s" % [label, actual, expected])

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
