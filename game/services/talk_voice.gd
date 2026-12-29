extends RefCounted
## How the characters sound: a handful of short hits each, played in the shape of the words. Every speech sound of a line
## gives its pitch, its length and the gap after it, so a line sounds the same every time and its letters come up with it.
## plan() is pure (no clock, no random, no sound); services/soundscape.gd plays what it lists.
##   {"length": seconds, "blips": [[at, clip index, pitch in semitones, dB]], "marks": [when each word starts],
##    "ends": [when each word is out]}
const FOLDER := "res://assets/audio/voices/"
## How fast everybody talks, and a voice's own "speed" on top of it (1 without one). Words must come up a little faster than
## they are read (about 260 words a minute, 22 letters a second), so nobody waits for them: the slowest voice makes about 24
## letters a second and the quickest about 35.
const SPEED := 1.5
## Hits of a voice closer than this (s) would run into one buzz, so a quick talker's syllables in between stay quiet, but never
## the one a sentence ends on, which says whether it was asked.
const APART := 0.085
## Seconds between words, how many hits, and dB that bring them all to one loudness in the game's mix. "moods": its own, before MOODS.
const VOICES := {
	"elder": {"gap": 0.27, "speed": 1.6, "hits": 10, "db": -1.3}, "otter": {"gap": 0.12, "hits": 10, "db": -5.5},
	"keeper": {"gap": 0.19, "speed": 1.25, "hits": 20, "db": -6.0}, "orange": {"gap": 0.13, "hits": 10, "db": -7.5}, "blue": {"gap": 0.13, "hits": 10, "db": -7.5},
	"crab": {"gap": 0.165, "speed": 1.2, "hits": 10, "db": -5.0, "moods": {"sleepy": [-4.0, 1.75, -1.0, -4.0]}}}
## With no voice of its own a speaker's letters still come up at this pace.
const QUIET := {"gap": 0.13, "hits": 0, "db": 0.0}
const SOUNDS: Array[String] = ["", "-", "!", "&", ",", ".", "?", "_", "1", "2", "aa", "ae", "ah", "ao", "aw", "ax", "ay", "b", "ch", "d", "dh", "eh", "er",
	"ey", "f", "g", "h", "ih", "iy", "jh", "k", "l", "m", "n", "ng", "ow", "oy", "p", "r", "s", "sh", "t", "th", "uh", "uw", "v", "w", "y", "z", "zh"]
## Vowel: semitones, relative length.
const VOWELS := {"iy": [3.0, 0.95], "ih": [2.0, 0.85], "eh": [1.0, 0.95], "ae": [0.0, 1.05], "aa": [-2.0, 1.1], "ah": [-1.0, 0.9], "ax": [-1.0, 0.75], "ao": [-2.0, 1.1],
	"uh": [-1.0, 0.85], "uw": [-1.0, 1.05], "er": [-1.0, 1.0], "ey": [1.0, 1.15], "ay": [-1.0, 1.15], "ow": [-1.0, 1.15], "aw": [-1.0, 1.15], "oy": [-1.0, 1.15]}
const STOPS := ["p", "b", "t", "d", "k", "g", "ch", "jh"]
const HISSES := ["f", "v", "s", "z", "sh", "zh", "th", "dh", "h"]
const NOSES := ["m", "n", "ng"]
const PAIRS := {"th": "th", "sh": "sh", "ch": "ch", "ng": "ng", "ph": "f", "ck": "k", "ee": "iy", "ea": "iy", "oo": "uw", "ou": "aw", "ow": "ow", "ai": "ey", "ay": "ey", "oa": "ow",
	"oi": "oy", "oy": "oy", "er": "er", "ir": "er", "ur": "er", "ar": "aa", "or": "ao", "qu": "k"}
const LETTERS := {"a": "ae", "e": "eh", "i": "ih", "o": "aa", "u": "ah", "y": "iy", "b": "b", "c": "k", "d": "d", "f": "f", "g": "g", "h": "h", "j": "jh", "k": "k", "l": "l", "m": "m",
	"n": "n", "p": "p", "q": "k", "r": "r", "s": "s", "t": "t", "v": "v", "w": "w", "x": "s", "z": "z"}
const STEPS := [0, 2, 1, 3, 1, 2, 0, 2]
## Mood: semitones, pace, lift, and dB if it is louder or softer.
const PLAIN := [0.0, 1.0, 0.0]
const MOODS := {"joy": [3.0, 0.8, 1.0], "surprised": [3.0, 0.85, 1.0], "sad": [-3.0, 1.4, -1.0], "thinking": [-1.0, 1.15, 0.0],
	"mad": [-2.0, 0.76, 0.0, 2.5], "startled": [6.0, 0.7, 1.0, 1.5]}
## A breathy sound's own small hit before its vowel.
const HISS_DB := -15.0

static func clip_path(who: String, index: int) -> String:
	return "%s%s/%02d.wav" % [FOLDER, who, index]

static func has(who: String) -> bool:
	return VOICES.has(who)

## A line that is a sound ("cue", a key of services/sound_cues.gd): no voice, and its words are there at once.
static func silent() -> Dictionary:
	return {"length": 0.0, "blips": [], "marks": PackedFloat32Array(), "ends": PackedFloat32Array()}

## `sounds`: {word: its speech sounds, two hex digits each}, for words the letters alone say wrong.
static func plan(who: String, text: String, mood: String = "normal", sounds: Dictionary = {}) -> Dictionary:
	var voice: Dictionary = VOICES.get(who, QUIET)
	var temper: Array = (voice.get("moods", {}) as Dictionary).get(mood, MOODS.get(mood, PLAIN))
	var db := float(voice.db) + (float(temper[3]) if temper.size() > 3 else 0.0)
	var gap := float(voice.gap)
	var pace := float(temper[1]) / (SPEED * float(voice.get("speed", 1.0)))
	var words := text.split(" ", false)
	var order := _order(who, int(voice.hits))
	var blips: Array = []
	var marks := PackedFloat32Array()
	var ends := PackedFloat32Array()
	var t := 0.02
	var turn := 0
	var hit_at := -INF
	for i in words.size():
		var word := _letters(words[i])
		var stop := _stop(words[i])
		var last := i == words.size() - 1 or stop in [".", "?", "!"]
		var end := stop if stop in ["?", "!"] else "."
		marks.append(t)
		if word.is_empty():
			ends.append(t)
			continue
		var step := float(STEPS[int(_unit(word + str(i)) * STEPS.size())])
		var syllables := _syllables(speech(word, sounds))
		for j in syllables.size():
			var syllable: Dictionary = syllables[j]
			var vowel: Array = VOWELS[syllable.vowel]
			var semitones := float(temper[0]) + step * (0.5 if temper[2] < 0.0 else 1.0) + float(vowel[0]) * 0.8 - (1.0 if j > 0 else 0.0) + _unit("%s%s%d.%d" % [who, word, i, j]) - 0.5
			if temper[2] < 0.0: semitones -= minf(3.0, i * 0.15)
			if last and j == syllables.size() - 1: semitones += (1.0 if temper[2] < 0.0 else 3.0) + 2.0 if end == "?" else (-1.0 if end == "!" else -2.5)
			if not order.is_empty() and (t - hit_at >= APART or last and j == syllables.size() - 1):
				hit_at = t
				var hit: int = order[turn % order.size()]
				turn += 1
				if syllable.on.any(func(sound: String) -> bool: return sound in HISSES):
					blips.append([t, hit, semitones + 5.0, db + HISS_DB])
					t += 0.03 * pace
				if syllable.on.any(func(sound: String) -> bool: return sound in STOPS): t += 0.012 * pace
				blips.append([t, hit, semitones, db - (2.5 if syllable.vowel == "ax" else 0.0)])
			t += gap * 0.8 * float(vowel[1]) * pace * (1.12 if syllable.off.any(func(sound: String) -> bool: return sound in NOSES) else 1.0)
		ends.append(t)
		t += gap * 0.4 * pace
		if stop in [".", "?", "!"]: t += gap * 1.4 * pace
		elif not stop.is_empty(): t += gap * 0.9 * pace
	return {"length": t, "blips": blips, "marks": marks, "ends": ends}

## How many letters of `text` are out `at` seconds into `plan`.
static func shown(plan_: Dictionary, text: String, at: float) -> int:
	var words := text.split(" ", false)
	var from := 0
	for i in words.size():
		var start := text.find(words[i], from)
		if at < plan_.marks[i]: return from
		var span := maxf(plan_.ends[i] - plan_.marks[i], 0.05)
		if at < plan_.marks[i] + span: return start + ceili(words[i].length() * (at - plan_.marks[i]) / span)
		from = start + words[i].length()
	return text.length()

## The seconds into `plan_` at which `letter` of `text` comes out (its length: when the last one has).
static func due(plan_: Dictionary, text: String, letter: int) -> float:
	var words := text.split(" ", false)
	var from := 0
	for i in words.size():
		var start := text.find(words[i], from)
		from = start + words[i].length()
		if letter < from: return lerpf(plan_.marks[i], plan_.ends[i], maxf(0.0, letter - start) / words[i].length())
	return plan_.ends[-1] if not words.is_empty() else 0.0

## A word's speech sounds: the list's, or what its letters say.
static func speech(word: String, sounds: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var known := str(sounds.get(word, ""))
	if not known.is_empty():
		for at in range(0, known.length() - 1, 2):
			var id := known.substr(at, 2).hex_to_int()
			if id > 9 and id < SOUNDS.size(): result.append(SOUNDS[id])
		return result
	var left := word.substr(0, word.length() - 1) if word.length() > 3 and word.ends_with("e") and not word[-2] in "aeiouy" else word
	var i := 0
	while i < left.length():
		var pair: Variant = PAIRS.get(left.substr(i, 2))
		if pair != null and i + 1 < left.length():
			result.append(pair)
			i += 1
		elif i == 0 and left[0] == "y": result.append("y")
		elif LETTERS.has(left[i]): result.append(LETTERS[left[i]])
		elif left[i].is_valid_int(): result.append_array(["ah", "n"])
		i += 1
	return result

static func _syllables(said: Array[String]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var lead: Array[String] = []
	for sound: String in said:
		if not VOWELS.has(sound):
			lead.append(sound)
			continue
		var on: Array[String] = lead.duplicate()
		result.append({"on": on, "vowel": sound, "off": [] as Array[String]})
		lead.clear()
	if result.is_empty(): result.append({"on": lead, "vowel": "ax", "off": [] as Array[String]})
	else: result[-1].off = lead
	return result

static func _letters(word: String) -> String:
	var result := ""
	for letter: String in word.to_lower():
		if LETTERS.has(letter) or letter == "'" or letter.is_valid_int(): result += letter
	return result

## What ends a word: its last mark that means a pause.
static func _stop(word: String) -> String:
	for at in range(word.length() - 1, -1, -1):
		if word[at] in ".?!,;:": return word[at]
		if LETTERS.has(word[at].to_lower()): break
	return ""

static func _order(who: String, count: int) -> Array:
	var order := range(count)
	order.sort_custom(func(a: int, b: int) -> bool: return _unit("%s#%d" % [who, a]) < _unit("%s#%d" % [who, b]))
	return order

## 0 to 1 from a text, the same on every phone.
static func _unit(text: String) -> float:
	var h := 2166136261
	for index in text.length(): h = ((h ^ text.unicode_at(index)) * 16777619) & 0xffffffff
	h ^= h >> 13
	return float((h * 1274126177) & 0xffffffff) / 4294967296.0
