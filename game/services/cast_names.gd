extends RefCounted
## What everybody in the story is called: content/cast_names.json, one entry for each by the fixed id its art, sounds and talk
## lines go by (the frog and the hanging plant are only talked about). Change a name there and it changes everywhere a player
## reads it.
##   "name": as a sentence says it ("Elder Cane", "the stamp keeper")
##   "short": as others call them ("Elder", "the keeper"); the name when it is left out
##   "pip": true for the two pips, whose name here is only for a pip whose player has none
## No other player text types a name. It writes a placeholder, here for "elder":
##   {elder} the name   {elder_short} the short one   {elder_tag} the name alone, for a name tag or calling out ("Stamp keeper")
##   {Elder} and {Elder_short} the same with a capital, to start a sentence ("The stamp keeper")
## fill() puts the names in. It is already called where words are loaded: the chapter descriptors (content/chapters/index.gd),
## the talk files (services/talk_script.gd), the release notes (services/changelog.gd) and PlayerCopy.text(). A PlayerCopy line
## with a name in it that a screen uses by itself goes through it there: CastNames.fill(PlayerCopy.THE_LINE).
## A pip goes by its player's name, which is only known where the words are shown: a talk line, a letter or a sign writes
## {orange_name} or {blue_name}, and whoever shows it calls put() with called(). In a talk that is services/talk_cues.gd words().
## test_cast_names.gd guards all of this. The story tools read the same file (claude-20261010/tools/cast_names.py), and
## scripts/release-notes.ps1 does for the release text.
const FILE := "res://content/cast_names.json"
const THE := "the "
## The placeholder for the name of the pip this player is not playing right now: solo the other pip, in a room the friend. Only
## the level knows who that is, so it is filled where the words are shown (presentation/level_talk.gd standing()).
const OTHER := "other_name"
const OTHER_TOKEN := "{" + OTHER + "}"
## The one for the pip this player is playing right now, filled in the same place.
const PLAYED := "played_name"
const PLAYED_TOKEN := "{" + PLAYED + "}"
## What OTHER says in a room with no name to show. put() gives it a capital at the start of a sentence.
const UNNAMED := "your friend"

static var _names: Dictionary = read()
## Placeholder without its braces -> the words it stands for.
static var _words: Dictionary = _worked_out(_names)
## The same for the two pips.
static var _pips: Dictionary = _pip_words(_names)
static var _placeholder := RegEx.create_from_string("\\{(\\w+)\\}")

static func names() -> Dictionary:
	return _names

## Every placeholder there is, without its braces.
static func placeholders() -> Array:
	return _words.keys()

## The name on `id`'s name tag, "" for nobody in the list.
static func tag(id: String) -> String:
	return str(_words.get(id + "_tag", ""))

static func fill(text: String) -> String:
	return put(text, _words)

## `text` with the words of `said` {placeholder without its braces: words} in it, all in one go: a player's name is never read
## for placeholders itself. The others are left for whoever fills them.
static func put(text: String, said: Dictionary) -> String:
	if not text.contains("{"): return text
	var result := ""
	var from := 0
	for found: RegExMatch in _placeholder.search_all(text):
		if not said.has(found.get_string(1)): continue
		var words := str(said[found.get_string(1)])
		if words == UNNAMED and _starts_sentence(text.left(found.get_start())): words = _capital(words)
		result += text.substr(from, found.get_start() - from) + words
		from = found.get_end()
	return result + text.substr(from)

## What put() needs for the pips: `players` {"orange_name", "blue_name", and "name" for {name}}, the name of the player behind each
## as this phone shows it. One left out or "" goes by the list's own.
static func called(players: Dictionary = {}) -> Dictionary:
	var said := _pips.duplicate()
	for key: String in players:
		if not str(players[key]).is_empty(): said[key] = str(players[key])
	return said

## Whether `text` calls a pip by name: its own, the one not being played, or the one being played.
static func names_pip(text: String) -> bool:
	return text.contains(OTHER_TOKEN) or text.contains(PLAYED_TOKEN) or text.contains("{") and _pips.keys().any(func(key: String) -> bool: return text.contains("{" + key + "}"))

## `value` with every string inside it filled, with `said` or the characters' names. What holds no name comes back as it is, not copied.
static func fill_all(value: Variant, said: Dictionary = _words) -> Variant:
	if value is String: return put(value, said)
	if not value is Array and not value is Dictionary: return value
	var made: Variant = value
	for at: Variant in value if value is Dictionary else range(value.size()):
		var filled: Variant = fill_all(value[at], said)
		if is_same(filled, value[at]): continue
		if is_same(made, value): made = value.duplicate()
		made[at] = filled
	return made

## Tests only: other names, or none ({}) to see the placeholders themselves.
static func use(other: Dictionary) -> void:
	_names = other
	_words = _worked_out(other)
	_pips = _pip_words(other)

static func read() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return parsed if parsed is Dictionary else {}

static func _worked_out(from: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for id: String in from:
		if from[id].has("pip"): continue
		var full := str(from[id].name)
		var forms := {"": full, "_short": str(from[id].get("short", full)), "_tag": _capital(full.trim_prefix(THE))}
		for form: String in forms:
			result[id + form] = forms[form]
			result[_capital(id) + form] = _capital(forms[form])
	return result

static func _pip_words(from: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for id: String in from:
		if from[id].has("pip"): result[id + "_name"] = str(from[id].name)
	return result

static func _starts_sentence(before: String) -> bool:
	var said := before.rstrip(" \n\"'“‘(")
	return said.is_empty() or said.right(1) in [".", "!", "?", "…"]

static func _capital(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)
