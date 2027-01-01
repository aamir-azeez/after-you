extends RefCounted
## Plays the actions of a talk's lines (services/talk_actions.gd) as their words come up, for the panel, the big moments and
## the bubbles alike. presentation/level_talk.gd hands it each line and answers who stands where; whoever types the line says
## how far it is (reached()). An action that lands (a tap, a snap) starts early enough to land on the word right after its tag;
## where the line has too little before that word, line() answers how long the words wait, so nobody writes offsets. It has no
## clock of its own: the characters and pips play and time what they do, so a pause that holds them holds it. Everything here
## is only drawn and heard: no tick, recording, save or room ever knows of it.
const TalkActions = preload("res://services/talk_actions.gd")
const VoiceBox = preload("res://presentation/kit/voice_box.gd")
const TalkVoice = preload("res://services/talk_voice.gd")
const Cast = preload("res://presentation/talk/talk_cast.gd")

## Nobody draws back farther than this for an action (m).
const MOST_BACK := 0.45
## A pose tips the head over the feet from this much of the height, and with less than CLEAR ahead of its near side (m, a head's
## half and a little air) it would bump into the next one.
const NECK := 0.57
const CLEAR := 0.3
## A "voice" row's hits are this much quieter (dB) for each one who joined before, and this much higher (semitones) than talk.
const QUIETER := 2.0
const BRIGHT := 3.0

var reduced := false
var soundscape: Node
## (id) -> its Node3D, or null when it does not stand here.
var figure: Callable
## (who does it, who or what it is at, as the tag says, "" for whoever is nearest, whether it has to point there) -> {"at": Vector3, "ids": who stands there,
## "each": where each of them is, "room": how far ahead (m) nobody stands, on the way there and from one to the other,
## "bodies": the same where `at` is a spot, which "room" ends at}.
var aimed: Callable
## (pip's slot, a point or Vector3.INF, whether all the way round to it): where a pip looks while it does something; a talk in
## play leaves pips as they are.
var look: Callable
## (id) -> whether the view goes to somebody other than the speaker who is about to do something: it begins once that is there.
var other: Callable
## (row): the speaker's sticker shows it too.
var sticker: Callable
## (0 to 1): a small shake of the view.
var shake: Callable
## (a spot's name): the view goes to look there.
var glance: Callable
## (place) -> rocks what stands at that place of the talk file.
var rock: Callable
## What is still to come, as written; "start": seconds from the line's first word, before 0 while the words wait.
var _left: Array = []
## Who has been heard on this line by a row's "voice", first first, and how many hits each has had.
var _joined: Array[String] = []
var _voiced := {}
## Who has started an action of the line up, and which line that is: a hit left over from an earlier one tells nobody.
var _started: Array[String] = []
var _line := 0
var _busy: Array[String] = []
## Where those of them look who turned to somebody for theirs: they stay so until that is over, whoever speaks meanwhile.
var _turned := {}
var _speaker := ""
## Whom the line is said to (talks_to()), and everyone who has spoken, the last one first.
var _to := ""
var _spoke: Array[String] = []
## Shows what the line gives those who hear it: once its words begin, or with something in it that `makes` them jump, on the hit.
var _hears: Callable
var _on_hit := false

## Whom `speaker` talks to: whoever the line names, else the last other one who spoke and stands here; "" for whoever is
## nearest. Both pips together are other than neither of them.
func talks_to(speaker: String, named: String = "") -> String:
	if not named.is_empty(): return named
	for id: String in _spoke:
		if not _pips(id, speaker) and (_stands(id) != null or VoiceBox.of(id) != null): return id
	return ""

## Every action of `acts` that has to point at somebody or something, in a line of `speaker` said to `to`: [who does it, at whom or what].
func aims(acts: Array, speaker: String, to: String) -> Array:
	var found: Array = []
	for act: Dictionary in acts:
		if act.do == TalkActions.GLANCE: continue
		for id: String in _asked(act, speaker):
			var row := TalkActions.row(id, act.do)
			var whom := _whom(act, row, speaker, to)
			if TalkActions.aims(row) and whom != TalkActions.CAMERA and _stands(id) != null: found.append([id, whom, row.get("behind", false)])
	return found

## Who or what `act` is at: a tag's own word, else whoever they talk to, or for somebody else's action the speaker.
static func _whom(act: Dictionary, row: Dictionary, speaker: String, to: String) -> String:
	return str(act.to) if not str(act.to).is_empty() else str(row.get("to", to if str(act.who).is_empty() else speaker))

static func _pips(one: String, other_: String) -> bool:
	return one == other_ or (one == "both" and other_ in ["p0", "p1"]) or (other_ == "both" and one in ["p0", "p1"])

## `speaker` starts a line that asks for `acts`, typed as `plan` (services/talk_voice.gd) has `text`; without one every action
## starts at once. What was held for the last line is let go. The seconds its words wait for an action to wind up. `to`: whom
## or what the line names as the one it is said to.
func line(acts: Array, speaker: String, plan: Dictionary = {}, text: String = "", hears: Callable = Callable(), to: String = "") -> float:
	_speaker = speaker
	_to = talks_to(speaker, to)
	_spoke.erase(speaker)
	if not speaker.is_empty(): _spoke.push_front(speaker)
	var going: Array[String] = []
	for id: String in _busy:
		var stands := _stands(id)
		if stands == null: continue
		# Whoever looks at the player and is asked to again goes on looking, with no glance away in between.
		stands.let_go()
		var stays: bool = id in _turned and stands.acting()
		if stays: _look(id, _turned[id], true)
		else: _turned.erase(id)
		if not stays and not acts.any(func(act: Dictionary) -> bool: return id in _ids(act) and str(TalkActions.row(id, str(act.do)).get("to", "")) == TalkActions.CAMERA): _look(id, Vector3.INF)
		if stands.acting(): going.append(id)
	_busy = going
	_left = []
	_started = []
	_joined = []
	_voiced = {}
	_line += 1
	_on_hit = false
	var wait := 0.0
	# Nobody's tag starts before one of theirs written earlier.
	var after := {}
	# When the last one of each action starts, for a row's "after".
	var began := {}
	for act: Dictionary in acts:
		if act.do == TalkActions.GLANCE:
			_left.append(act.merged({"start": TalkVoice.due(plan, text, int(act.at)) if not plan.is_empty() else 0.0}))
			continue
		var start := 0.0
		var lead := 0.0
		var gap := 0.0
		for doer: Dictionary in _doers(act):
			gap = maxf(gap, float(doer.row.get("after", 0.0)))
			_on_hit = _on_hit or (doer.row.has("makes") and doer.stands != null and not reduced)
			# A "voice" row's hits are its own sounds, which no word waits for.
			if doer.stands != null and doer.stands.has_method("lead") and not reduced and not doer.row.has("voice"): lead = maxf(lead, doer.stands.lead(doer.row, doer.aim))
		if not plan.is_empty(): start = TalkVoice.due(plan, text, int(act.at)) - lead
		for id: String in _ids(act): start = maxf(start, after.get(id, -INF))
		if gap > 0.0 and began.has(act.do): start = maxf(start, float(began[act.do]) + gap)
		began[act.do] = start
		for id: String in _ids(act): after[id] = start
		wait = maxf(wait, -start)
		_left.append(act.merged({"start": start}))
	_hears = hears
	if wait == 0.0 and not _on_hit: _heard()
	return wait

## The line is `at` seconds past its first word, before 0 while its words wait. Told on after its end too: whoever still has
## an action of theirs to land, or only just begun, starts the next one after it.
func reached(at: float) -> void:
	var held: Array[String] = []
	var next := 0
	while next < _left.size():
		var act: Dictionary = _left[next]
		var ids := [] if act.do == TalkActions.GLANCE else _ids(act)
		if at >= float(act.start) and not ids.any(func(id: String) -> bool: return id in held or _landing(id)):
			if not act.has("shown") and other.is_valid() and ids.any(func(id: String) -> bool: return id != _speaker and other.call(id)):
				# The words stand still until the view is there, and so does this.
				act.shown = true
				return
			_left.remove_at(next)
			_play(act, false)
		else:
			held.append_array(ids)
			next += 1
	if at >= 0.0 and not _on_hit: _heard()

## The line's next word comes out: whoever says it bobs a little with it, like their sticker.
func word() -> void:
	if reduced: return
	for id: String in _ids({"who": ""}):
		# Whoever isn't here is heard out of something that is.
		var stands: Node = _stands(id) if _stands(id) != null else VoiceBox.of(id)
		if stands != null and stands.has_method("say_word"): stands.say_word()

## The rest of the line came at once, by a tap: what was still to come is not made up for, whoever would have ended in a pose stands in it.
func through() -> void:
	var last := {}
	for act: Dictionary in _left:
		if act.do != TalkActions.GLANCE: last[act.who] = act
	_left = []
	for act: Dictionary in last.values(): _play(act, true)
	_heard()

## `id` is at once where doing `action` would have left it for good (a row's "rest"); nothing for any other action.
func settle(id: String, action: String) -> void:
	var row := TalkActions.row(id, action)
	var stands := _stands(id)
	if row.has("rest") and stands != null and stands.has_method("settle"): stands.settle(row)

## The talk is over, skipped or left: everyone goes back to standing.
func stop() -> void:
	_left = []
	_hears = Callable()
	_speaker = ""
	_to = ""
	_spoke.clear()
	for id: String in _busy:
		var stands := _stands(id)
		if stands == null: continue
		_look(id, Vector3.INF)
		stands.end_action()
	_busy.clear()
	_turned.clear()

func _heard() -> void:
	var hears := _hears
	_hears = Callable()
	if hears.is_valid(): hears.call()

func _stands(id: String) -> Node3D:
	return figure.call(id) if figure.is_valid() else null

## Who `act` asks, by id.
func _ids(act: Dictionary) -> Array:
	return _asked(act, _speaker)

static func _asked(act: Dictionary, speaker: String) -> Array:
	var who: String = speaker if str(act.who).is_empty() else act.who
	return ["p0", "p1"] if who == "both" else [who]

func _landing(id: String) -> bool:
	if reduced or id not in _started: return false
	var stands := _stands(id)
	return stands != null and stands.has_method("landing") and stands.landing()

func _look(id: String, at: Vector3, whole := false) -> void:
	if id in TalkActions.PIPS and look.is_valid(): look.call(id, at, whole)

## Everyone who does `act`, how it is done from where they stand now, and at whom: {"id", "row", "stands", "ids", "at", "aim"}.
## Two of them get one after the other from an action that goes from one to the next ("sweep"); with less room ahead than it
## takes ("reach") it is done close to the body ("near"), or from that much further back, so no cane or claw ever ends up in
## somebody; and a pose leans no farther than the next head.
func _doers(act: Dictionary) -> Array:
	var found: Array = []
	for id: String in _ids(act):
		var row := TalkActions.row(id, act.do)
		if row.is_empty(): continue
		var stands := _stands(id)
		if stands != null and not stands.has_method("do_action"): stands = null
		var there: Dictionary = aimed.call(id, _whom(act, row, _speaker, _to), TalkActions.aims(row)) if stands != null and aimed.is_valid() else {"at": Vector3.INF, "ids": []}
		var at: Vector3 = there.at
		if (row.has("sweep") or row.has("ponder")) and there.get("each", []).size() == 2:
			at = there.each[0]
			row = row.merged({"next": there.each[1]})
		var missing := float(row.get("reach", 0.0)) - float(there.get("room", INF))
		if missing > 0.0: row = row.merged({"clip": row.near} if row.has("near") else {"room": minf(missing, MOST_BACK)}, true)
		elif not row.has("clip") and stands != null: row = _short_of(row, float(there.get("bodies", there.get("room", INF))) - CLEAR, stands.height() if stands.has_method("height") else 1.0)
		found.append({"id": id, "row": row, "stands": stands, "ids": there.ids, "at": at, "aim": at if bool(row.get("turn", false)) else Vector3.INF})
	return found

## `row` with its poses leaning and stepping forward no more than `room` (m) takes the head of somebody `tall`.
static func _short_of(row: Dictionary, room: float, tall: float) -> Dictionary:
	var most := 0.0
	for key: Array in row.get("act", []): most = maxf(most, sin(deg_to_rad(float(key[1].get("lean", 0.0)))) * NECK * tall - float(key[1].get("back", 0.0)))
	if most <= maxf(room, 0.0): return row
	var part := maxf(room, 0.0) / most
	return row.merged({"act": row.act.map(func(key: Array) -> Array:
		var pose: Dictionary = key[1].duplicate()
		if float(pose.get("lean", 0.0)) > 0.0: pose.lean = float(pose.lean) * part
		if float(pose.get("back", 0.0)) < 0.0: pose.back = float(pose.back) * part
		return [key[0], pose])}, true)

func _play(act: Dictionary, over: bool) -> void:
	# A tap that brought the whole line leaves no time to look.
	if act.do == TalkActions.GLANCE:
		if not over and not reduced and glance.is_valid(): glance.call(str(act.to))
		return
	for doer: Dictionary in _doers(act):
		var id: String = doer.id
		var row: Dictionary = doer.row
		# Whoever sits down takes its time over it, however quick the tap was.
		var skips := over and not row.has("rest")
		if str(act.who).is_empty() and not skips and sticker.is_valid(): sticker.call(row)
		if doer.stands == null:
			# Only heard, over the whistle.
			if not skips: _land(row.merged({"shake": 0.0}, true), id, [], _line)
		elif not skips or bool(row.get("hold", false)):
			_look(id, doer.aim, bool(row.get("round", false)))
			if bool(row.get("round", false)) or TalkActions.aims(row): _turned[id] = doer.aim
			else: _turned.erase(id)
			if id not in _busy: _busy.append(id)
			if id not in _started: _started.append(id)
			if not over and not reduced and bool(row.get("rocks", false)) and rock.is_valid(): rock.call(str(act.to))
			doer.stands.do_action(row, doer.at if row.has("play") else doer.aim, _land.bind(row, id, doer.ids, _line), reduced, skips)

## An action lands: its sound, its shake, and what it makes its target do. None of it with Reduce motion, where nothing moves.
func _land(row: Dictionary, by: String, ids: Array, asked: int) -> void:
	if reduced: return
	if row.has("sound") and is_instance_valid(soundscape): soundscape.play_fixed_cue(row.sound)
	if row.has("voice") and asked == _line: _hit_voice(by, row.voice)
	if float(row.get("shake", 0.0)) > 0.0 and shake.is_valid(): shake.call(float(row.shake))
	if not row.has("makes"): return
	if asked == _line: _heard()
	if row.has("next") and ids.size() == 2: ids = [ids[1 if _stands(by).swept() else 0]]
	for id: String in ids:
		var made := TalkActions.row(id, row.makes)
		var stands := _stands(id)
		if made.is_empty() or stands == null or not stands.has_method("do_action"): continue
		stands.do_action(made, _stands(by).global_position, Callable(), false)

## The next hit of `by`'s own voice in `pitches`, one of the clips its talk is made of.
func _hit_voice(by: String, pitches: Array) -> void:
	var done := int(_voiced.get(by, 0))
	if done >= pitches.size() or not is_instance_valid(soundscape) or not soundscape.has_method("say_blip"): return
	_voiced[by] = done + 1
	if by not in _joined: _joined.append(by)
	var who: String = Cast.voices(by)[0]
	if not TalkVoice.has(who): return
	var voice: Dictionary = TalkVoice.VOICES[who]
	var order := _joined.find(by)
	soundscape.say_blip(who, [0.0, (done * 3 + order) % int(voice.hits), BRIGHT + float(pitches[done]), float(voice.db) - QUIETER * order])
