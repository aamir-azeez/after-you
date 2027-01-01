extends RefCounted
## What a character does as it talks, written in a line's own text as a tag that nobody sees: "Is that MY shell? <claw_snap>
## Hands off!" plays it when the typing gets there.
##   <claw_snap>        whoever says the line does it, to whoever they talk to
##   <cane_point:lift>  at something else: orange, blue, you (the pip whose turn it is), friend (the other one), both, a
##                      character, or a spot the talk file names ("spots": {"lift": [x, z] cm, [x, z, floor], or the name of a node that stands in the level})
##   <crab:claw_shake>  somebody else does it meanwhile; <crab:claw_shake:blue> to somebody
##   <face_camera>      turns, slowly, to whoever sees the talk (to CAMERA; also a target: <point:camera>)
##   <glance:lift>      nobody does anything: the talk's camera goes to look at a spot, or at somebody, and comes back (talk_shot.gd glance())
## take() reads the tags out where a line's pages are made (services/talk_cues.gd pages), so nothing after it (words, lengths,
## voice, what is kept) ever has one. presentation/talk/talk_acts.gd plays them.
##
## The actions are data: "actions" in assets/characters/<id>.json beside the character's clips, and in pip.json for the pips. A
## new one is a clip and a row. {} is a whole row: the clip has the action's name. A row may have:
##   "clip"    another clip of the model          "act"    poses in place of one, [[second, pose]] (presentation/feelings.gd)
##   "until"   while the clip is not made yet, the clip or the plain action (PLAIN) it plays instead
##   "turn_rate" how quickly it turns for it (a second), where it takes its time
##   "turn"    it turns to its target first, and the talk's camera comes round so that both are seen (talk_shot.gd AIMED)
##   "behind"  of a "turn" at somebody far off: seen from just behind and over whoever does it (talk_shot.gd _from_behind())
##   "partly"  of a "turn": no farther than whoever talks does, for a nod or a wave, which are not aimed
##   "hold"    it stays in the last pose until the line is over
##   "round"   a pip turns all the way to its target, its back to the camera if that is where it is
##   "rest"    a looping clip it stays in from then on (it has sat down), also once the talk is over or skipped, until it
##             walks or does something else; "talks" the one it talks in meanwhile
##   "sweep"   [from, to] seconds in which it goes on from the first of two targets (both) to the second; else it is at the
##             middle between them     "reach"   how far ahead (m) its clip goes: with somebody closer than that it draws
##             back so far, or plays the clip "near" instead
##   "hit"     [seconds] it lands at, the first on the word after its tag (presentation/talk/talk_acts.gd), for: "sound" (a cue), "shake" (0 to 1, of the view), "makes" (what its target does)
##   "hold_at" a pip stays at that second of its "act" until the talk lets go of it, then goes through the rest
##   "mood"    the face it is done with, on its sticker too (presentation/feelings.gd LIST)
##   "rocks"   what stands at the place it is aimed at rocks (presentation/level_talk.gd _rock)
##   "play"    a move the pip has already ("bonk", "lick")
##   "face"    the eyes it has all through (presentation/spirit_look.gd), also with Reduce motion on
##   "after"   seconds after the last one to start the same action on this line, so that several never move in step
##   "voice"   [semitones] a short hit of its own voice at each "hit" in turn, quieter for each that has joined before it
##   "through" a pip does it to the end, also while it is still walking in (what it does to a goal, kit/pieces/goal.gd); "go" in
##             its poses is how much of the way to its target it has hopped, and how high there
##   "ponder"  seconds it looks at the first of two targets and then the other, before it begins; "to": whom, when the tag says nobody
## The PLAIN names work for everyone: a character's own row or clip, else the pips' pose laid on its model.
const CastNames = preload("res://services/cast_names.gd")
const FOLDER := "res://assets/characters/"
const PIP := "pip"
const PIPS := ["orange", "blue", "pip", "friend", "both", "p0", "p1"]
const YOU := "you"
## The player, not a pip: whoever looks through the camera.
const CAMERA := "camera"
const PLAIN := ["point", "nod", "shake_head", "shrug", "wave", "happy", "sad", "surprised", "thinking", "face_camera"]
const GLANCE := "glance"
static var _tag := RegEx.create_from_string("<([^<>]*)>")
static var _tables := {}

## `text` without its tags, and what they ask for, in order: [{"at": the letter it starts on, "who": "" for the speaker, "do",
## "to": "" for whoever they talk to}].
static func take(text: String) -> Dictionary:
	if not text.contains("<"): return {"text": text, "acts": []}
	var clean := ""
	var acts: Array = []
	var from := 0
	for found: RegExMatch in _tag.search_all(text):
		clean += text.substr(from, found.get_start() - from)
		from = found.get_end()
		# A tag stands between two spaces like a word: one of them goes with it.
		if (clean.is_empty() or clean.ends_with(" ")) and text.substr(from, 1) == " ": from += 1
		acts.append(_asked(found.get_string(1), clean.length()))
	clean += text.substr(from)
	clean = clean.strip_edges(false, true)
	for act: Dictionary in acts: act.at = mini(act.at, clean.length())
	return {"text": clean, "acts": acts}

static func _asked(tag: String, at: int) -> Dictionary:
	var parts := tag.split(":")
	var who := ""
	if parts.size() > 1 and speaks(parts[0]):
		who = parts[0]
		parts.remove_at(0)
	return {"at": at, "who": who, "do": parts[0], "to": ":".join(parts.slice(1))}

## `acts` of a text that has the names of `called` in it now (services/cast_names.gd put()).
static func moved(acts: Array, text: String, called: Dictionary) -> Array:
	if not text.contains("{"): return acts
	return acts.map(func(act: Dictionary) -> Dictionary: return act.merged({"at": CastNames.put(text.left(int(act.at)), called).length()}, true))

static func speaks(id: String) -> bool:
	return id in PIPS or CastNames.names().has(id)

## The actions `id` has of its own.
static func table(id: String) -> Dictionary:
	return _about(PIP if id in PIPS else id).get("actions", {})

static func _about(id: String) -> Dictionary:
	if not _tables.has(id):
		var file := FOLDER + id + ".json"
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
		_tables[id] = read if read is Dictionary else {}
	return _tables[id]

static func has(id: String, action: String) -> bool:
	return table(id).has(action) or (action in PLAIN and not table(id).is_empty())

## Whether an action really has to point at its target.
static func aims(row_: Dictionary) -> bool:
	return bool(row_.get("turn", false)) and not ["partly", "round", "ponder"].any(func(key: String) -> bool: return row_.has(key)) and str(row_.get("to", "")) != CAMERA

## `action` as `id` can do it now: its row with the "clip" its model has, or an "act" to lay on it. {} when it has no such action.
static func row(id: String, action: String) -> Dictionary:
	if not has(id, action): return {}
	var plain: Dictionary = table(PIP).get(action, {}) if action in PLAIN else {}
	var own: Dictionary = plain.merged(table(id).get(action, {}), true)
	if id in PIPS: return own
	var clips: Dictionary = _about(id).get("clips", {})
	for clip: String in [str(own.get("clip", action)), str(own.get("until", ""))]:
		if clips.has(clip): return own.merged({"clip": clip}, true)
	own.erase("clip")
	if not own.has("act"): own.act = table(PIP).get(own.get("until", ""), {}).get("act", [])
	return own

## Every action of `id` still played with something else: the clip it waits for.
static func waiting(id: String) -> Array[String]:
	var found: Array[String] = []
	var clips: Dictionary = _about(id).get("clips", {})
	for action: String in table(id):
		var clip := str(table(id)[action].get("clip", action))
		if id != PIP and not clips.has(clip): found.append(clip)
	return found

## The seconds a posed row takes.
static func length(act: Array) -> float:
	return float(act.back()[0]) if not act.is_empty() else 0.0

## An action that lands nowhere is seen this long before the same one's next (s).
const SEEN := 0.5

## Whether a row `now` seconds in still has something to show before the next one may take its place: its last hit, or for one
## without any a moment of it.
static func busy(row_: Dictionary, now: float) -> bool:
	return not row_.is_empty() and now < float(row_.hit.back() if row_.has("hit") else SEEN)

## How many of a row's hits lie after `was` and up to `now`.
static func hits(row_: Dictionary, was: float, now: float) -> int:
	return row_.get("hit", []).filter(func(at: float) -> bool: return at > was and at <= now).size()

## What is wrong with the tags of a talk file, one line each with the words it is about.
static func problems(level: Dictionary) -> Array[String]:
	var found: Array[String] = []
	for scene: Dictionary in level.get("scenes", []): _look(scene.get("lines", []), str(scene.get("trigger", "")), level.get("spots", {}), found)
	_look(level.get("lines", []), "lines", level.get("spots", {}), found)
	return found

static func _look(lines: Array, where: String, spots: Dictionary, found: Array[String]) -> void:
	for line: Dictionary in lines:
		var speaker := str(line.get("speaker", line.get("choice", "")))
		_words(line, speaker, where, spots, found)
		for option: Dictionary in line.get("options", []) + line.get("replies", []):
			_words(option, str(line.get("choice", line.get("by", "orange"))), where, spots, found)
			_look(option.get("leads_to", option.get("then", [])), where, spots, found)
		_look(line.get("then", []), where, spots, found)

static func _words(said: Dictionary, speaker: String, where: String, spots: Dictionary, found: Array[String]) -> void:
	for key: String in ["text", "text_without_name"]: _each(said.get(key), speaker, where, spots, found)
	for by_temper: Dictionary in ([said.variants] if said.get("variants") is Dictionary else []) + (said.pairs.values() if said.get("pairs") is Dictionary else []):
		for temper: String in by_temper: _each(by_temper[temper], speaker, where, spots, found)

static func _each(pages: Variant, speaker: String, where: String, spots: Dictionary, found: Array[String]) -> void:
	for page: Variant in pages if pages is Array else [pages]:
		if not page is String: continue
		var read := take(page)
		var wrong: Array[String] = []
		if read.text.contains("<") or read.text.contains(">"): wrong.append("a tag is not closed")
		for act: Dictionary in read.acts:
			var who := speaker if act.who.is_empty() else str(act.who)
			if act.do == GLANCE:
				if not (spots.has(act.to) or speaks(act.to)): wrong.append("no spot %s" % act.to)
				continue
			if not has(who, act.do): wrong.append("%s has no action %s" % [who if not who.is_empty() else "nobody", act.do])
			if not (act.to.is_empty() or act.to == YOU or speaks(act.to) or spots.has(act.to)): wrong.append("no spot %s" % act.to)
		for each: String in wrong: found.append("%s, \"%s\": %s" % [where, page, each])
