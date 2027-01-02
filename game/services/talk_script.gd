extends RefCounted
## The words of a level: one data file per level, content/talk/<level id with _ for ->.json, for a chapter that has a story
## (its descriptor's "story"), so a level needs no code to have a talk. Where things happen, who stands where and what draws the
## pictures is the level's story file (content/story/layer.gd). A file is one level of the story script as it is:
##   {"id", "scenes": [{"trigger", "lines": [...]}], "cues": {}, "cast": {}, "sounds": {}}
##   line      {"speaker", "mood" (presentation/feelings.gd), "place": "panel", "bubble" or "moment", "text": [pages, one tap each]}, or "variants"
##             {personality: [pages]} for "text", or "pairs" {the other pip's personality: {the speaker's own: [pages]}} for an answer
##             that goes by how both of them are; "text_without_name" beside a text that uses {name}; {orange_name} and {blue_name}
##             are the pips' (services/cast_names.gd); "listeners" {speaker: feeling} for who only hears it and shows it (they jump
##             when it is shouted); "moods" {personality: feeling} for those whose words its "mood" would contradict
##             "cue": a sound of services/sound_cues.gd played for the line in place of a voice; a text written "*CRUNCH*" is one
##   choice    {"choice": "orange" or "blue", "options": [{"text" or "variants": one string each, "leads_to": [lines]}]}
##   picture   {"picture": what the art shows here, "kind", "look"}: never drawn as words. "kind" says who draws it and "look" which
##             one, {"kind": "film", "look": a film's name}; with neither the talk goes straight on (level_talk.gd picture_due)
##   any line or picture may have a "mark", the name the story file knows it by (content/story/layer.gd)
## A scene with "chatter": true is small talk with no story in it: a player may turn its bubbles off (presentation/
## level_talk.gd). One without it is always said.
## One scene is one talk; its trigger is its id. "cues" adds to a trigger what the script leaves open: {"on": "spot", "at":
## [x, z] cm, "near": cm, "surface": floor, "stage"} for a place, "fixed": true when "orange" and "blue" are the pips of
## those colours (else they are the player and their friend), "view": "level" to keep the level's own camera, "walk":
## {speaker: [x, z] cm}, "talk": the talk a scene is part of when several play as one (one Skip, one time heard), "points": a play
## control shown with it, or with no words at all (presentation/chapter_controls.gd point_at), "leaves": which answer leaves the
## level (0 the first), and "hook" with "needs_answer" for the scene's line "hook_at" (the first; those up to "hook_to" go with it), "of": the node of the level whose noise the line is,
## its word starting "beside" [right, up] m from it and "grow" times as big (1) (presentation/talk/sound_word.gd).
## "cast" stands characters in the level, in the shape of a dressing's "talkers". "sounds" {word: speech sounds} is services/talk_voice.gd's.
## An action is a tag in the words, "Hands off! <claw_snap>" (services/talk_actions.gd); "spots" {name: [x, z] cm, or the name of a node that stands in the level} are the places one points at.
## lines() turns that into the cue lines services/talk_cues.gd and services/talk_run.gd work with, and spoken() picks
## the words a talk is said with, as it starts. Pure data: nothing here draws, saves or asks the game.
const CastNames = preload("res://services/cast_names.gd")
const Personality = preload("res://services/personality.gd")
const TalkActions = preload("res://services/talk_actions.gd")
const FOLDER := "res://content/talk/"
## The place of a talk nothing else starts: the screen holds the level for these, whatever they are made of.
const HELD := ["open", "stage_open", "stage_done", "before_ending", "done"]
const PLAYER := "orange"
const FRIEND := "blue"
## The speakers that are pips here, not characters.
const PIPS := [PLAYER, FRIEND, "pip", "friend", "both"]
## Whom a pip answers in a line of "pairs".
const OTHER := {PLAYER: FRIEND, FRIEND: PLAYER, "pip": "friend", "friend": "pip"}
## Tests read their own folder.
static var folder := FOLDER

static func path(chapter_key: String) -> String:
	return folder + chapter_key.get_slice("@", 0).replace("-", "_") + ".json"

## A talk file's content with the characters' names filled in ({elder}, services/cast_names.gd), {} when there is none or it
## does not load.
static func read(file: String) -> Dictionary:
	if file.is_empty() or not FileAccess.file_exists(file): return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	return CastNames.fill_all(parsed) if parsed is Dictionary else {}

## What a trigger's name says: when it is, and in which stage.
static func cue(trigger: String) -> Dictionary:
	var kind := trigger.get_slice(":", 0)
	var rest := trigger.trim_prefix(kind).trim_prefix(":")
	match kind:
		"open": return {"on": "open"} if rest.is_empty() else {"on": "stage_open", "stage": rest}
		"stage_done", "turn": return {"on": kind, "stage": rest}
		"item_placed": return {"on": "rests:" + rest}
	return {"on": trigger}

## Every scene of `level` as cue lines: a held talk line by line (each "full", with its "talk" and its "on"), bubbles in play
## as one cue with the rest behind it ("then").
static func lines(level: Dictionary) -> Array:
	var result: Array = []
	for scene: Dictionary in level.get("scenes", []):
		var trigger := str(scene.get("trigger", ""))
		var when := cue(trigger)
		when.merge(level.get("cues", {}).get(trigger, {}), true)
		when.talk = str(when.get("talk", trigger))
		if scene.get("chatter", false): when.chatter = true
		var said := _lines(scene.get("lines", []), trigger, "panel")
		if said.is_empty() and when.has("points"): said = [{"id": trigger, "place": "bubble", "text": ""}]
		if trigger.is_empty() or said.is_empty(): continue
		_one_line_cues(when, said)
		if str(when.on) in HELD or _holds(said):
			when.full = true
			for line: Dictionary in said: result.append(line.merged(when))
		else:
			var first: Dictionary = said[0].merged(when)
			first.then = said.slice(1)
			result.append(first)
	return result

## What a cue says about one line or one answer goes there, and not on the rest of the scene.
static func _one_line_cues(when: Dictionary, said: Array) -> void:
	for key: String in ["hook", "needs_answer"]:
		if when.has(key): said[int(when.get("hook_at", 0))][key] = when[key]
	# The lines after it that go with it: said with it, or not at all.
	for index in range(int(when.get("hook_at", 0)) + 1, int(when.get("hook_to", -1)) + 1): said[index].page_of = said[int(when.get("hook_at", 0))].id
	for line: Dictionary in said:
		if when.has("leaves") and line.has("replies"): line.replies[int(when.leaves)].does = "leave"
	for key: String in ["hook", "needs_answer", "hook_at", "hook_to", "leaves"]: when.erase(key)

static func _holds(said: Array) -> bool:
	return said.any(func(line: Dictionary) -> bool: return line.has("replies") or line.has("picture") or str(line.place) != "bubble")

static func _lines(source: Array, id: String, place: String) -> Array:
	var result: Array = []
	for index in source.size():
		var line: Dictionary = source[index]
		var line_id := "%s.%d" % [id, index]
		if line.has("picture"):
			var art := {"kind": str(line.get("kind", "")), "look": str(line.get("look", ""))}
			if line.has("variant"): art.variant = int(line.variant)
			result.append({"id": line_id, "picture": art, "place": place, "text": ""})
		elif line.has("choice"):
			var by := str(line.choice)
			var replies: Array = []
			for at in line.options.size():
				var option: Dictionary = line.options[at]
				# What was picked is said out loud by the pip, then what it leads to.
				var said := {"id": "%s.%d" % [line_id, at], "speaker": by, "mood": "normal", "place": place, "text": str(option.get("text", "")), "picked": true}
				if option.get("variants") is Dictionary: said.variants = option.variants
				if option.has("to"): said.to = str(option.to)
				var reply := {"text": said.text, "then": [said] + _lines(option.get("leads_to", []), said.id, place)}
				if said.has("variants"): reply.variants = said.variants
				replies.append(reply)
			# The answers stand beside the line they answer.
			if result.is_empty() or result[-1].has("picture") or result[-1].has("replies"): result.append({"id": line_id, "speaker": by, "mood": "normal", "place": place, "text": ""})
			result[-1].replies = replies
			result[-1].by = by
		else:
			var said: Dictionary = line.duplicate()
			said.id = line_id
			if said.get("text") == null: said.erase("text")
			said.place = str(said.get("place", "panel"))
			if not said.has("cue"):
				var noise := _noise(said.get("text"))
				if not noise.is_empty(): said.cue = noise
			place = said.place
			result.append(said)
	return result

## The cue of a line written as a noise, "*CRUNCH*" -> "talk_crunch", "" for speech. A cue nobody made yet is silent.
static func _noise(text: Variant) -> String:
	var written: String = TalkActions.take(str(text[0]) if text is Array and text.size() == 1 else str(text) if text is String else "").text
	return "talk_" + written.trim_prefix("*").trim_suffix("*").to_snake_case() if written.length() > 2 and written.begins_with("*") and written.ends_with("*") else ""

## `source` as it is said by speakers with `personalities` {"orange": one, "blue": one}, the answers `blue` gives already picked
## (`answers_for` names whose answers are the game's). The same talk always comes out the same.
static func spoken(source: Array, personalities: Dictionary, answers_for: Array = [FRIEND]) -> Array:
	var result: Array = []
	for index in source.size():
		var line: Dictionary = source[index].duplicate()
		var speaker := str(line.get("speaker", ""))
		_word(line, str(personalities.get(speaker, "")), str(personalities.get(OTHER.get(speaker, ""), "")))
		_ask(line)
		var picked: Array = []
		if line.has("replies"):
			var by := str(line.get("by", PLAYER))
			var temper := str(personalities.get(by, ""))
			var replies: Array = line.replies.map(func(reply: Dictionary) -> Dictionary:
				var each := reply.duplicate()
				_word(each, temper)
				if each.has("then"): each.then = spoken(each.then, personalities, answers_for)
				return each)
			if by in answers_for:
				line.erase("replies")
				picked = replies[_answer(str(line.get("id", "")), temper, replies.size())].get("then", [])
			else: line.replies = replies
		if line.has("then"): line.then = spoken(line.then, personalities, answers_for)
		result.append(line)
		result.append_array(picked)
	return result

## Four answers are one for each personality; of fewer, the personality and the line decide.
static func _answer(id: String, temper: String, count: int) -> int:
	return Personality.LIST.find(temper if temper in Personality.LIST else Personality.NEUTRAL) if count == Personality.LIST.size() else posmod((id + temper).hash(), count)

## A pip's plain question is asked curiously: with no feeling of its own it would show its personality's face, a wink or a grin.
static func _ask(line: Dictionary) -> void:
	if str(line.get("speaker", "")) not in PIPS or str(line.get("mood", "normal")) != "normal": return
	var text: Variant = line.get("text", "")
	var said := str(text.back()) if text is Array and not text.is_empty() else str(text)
	if TalkActions.take(said).text.ends_with("?"): line.mood = "thinking"

static func _word(line: Dictionary, temper: String, other: String = "") -> void:
	if line.get("pairs") is Dictionary:
		line.variants = line.pairs.get(other, line.pairs.get(Personality.NEUTRAL, {}))
		line.erase("pairs")
	if line.get("moods", {}).has(temper): line.mood = line.moods[temper]
	if not line.get("variants") is Dictionary: return
	var variants: Dictionary = line.variants
	line.erase("variants")
	line.text = variants.get(temper, line.get("text", "") if line.has("text") and not str(line.text).is_empty() else variants.get(Personality.NEUTRAL, ""))
