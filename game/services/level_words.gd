extends RefCounted
## The story's letters and hints. Their words are private, so no file of the repo holds them: the story tools write FILE into a
## build with the story on.
##   {"letters": {level id: {"text", "sender", "sign_off", "friend": a friend may sign it instead, "hello": its first line, "to": the envelope's line, "ps"}},
##    "hints": {a PlayerCopy constant's name: [its steps] or its one line}}
## A hint's name with _SOLO after it is the solo wording of that hint. Every version of a level shares its words. With the story
## off (Index.STORY), or no file, or no entry, today's words stand.
const Index = preload("res://content/chapters/index.gd")
const CastNames = preload("res://services/cast_names.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const FILE := "res://content/talk/letters_hints.json"
const SOLO := "_SOLO"

## Tests read their own file, whatever the story switch says.
static var file := FILE
static var _read_from := ""
static var _words: Dictionary = {}
## Today's hint line -> the names in the file that say it.
static var _names: Dictionary = {}

## What the story puts on a chapter's letter (the fields of Registry.letter it replaces, and its "hello", "to" and "ps"), {} for none.
## The pips' names in it are for whoever shows it (services/cast_names.gd called()).
static func letter(chapter_key: String) -> Dictionary:
	var own: Dictionary = _of(chapter_key).get("letters", {}).get(_level(chapter_key), {})
	if str(own.get("text", "")).is_empty(): return {}
	var told: Dictionary = CastNames.fill_all({"body": str(own.text), "signoff": str(own.get("sign_off", "")), "from": str(own.get("sender", "")),
		"friend_signs": bool(own.get("friend", false)), "hello": str(own.get("hello", "")), "ps": str(own.get("ps", ""))})
	# With none of its own the envelope keeps the card's line.
	if not str(own.get("to", "")).is_empty(): told.to = CastNames.fill(str(own.to))
	# A sign-off that already names the sender is not signed a second time.
	if CastNames.names_pip(told.signoff): told.merge({"from": "", "friend_signs": false}, true)
	elif not told.from.is_empty() and told.signoff.containsn(told.from.get_slice(" ", told.from.get_slice_count(" ") - 1)): told.from = ""
	return told

## A line of a chapter's turn as the player reads it: PlayerCopy.from_canonical, with a hint in the story's words when it has
## them. For a line that stands on the screen (a goal's place): a hint itself is Elder's to tell, a step at a time (steps()).
static func line(chapter_key: String, value: String, solo: bool) -> String:
	var said := _hint(chapter_key, value, solo)
	return PlayerCopy.from_canonical(value, solo) if said.is_empty() else said[0]

## A turn's hint as the free line of a level or its page: none with the story on, when Elder tells it (presentation/ask_elder.gd).
static func free_hint(said: String) -> String:
	return "" if Index.story_on() else said

## Every step of a turn's hint, however many it has; today's one line when the story has no words for it.
static func steps(chapter_key: String, value: String, solo: bool) -> PackedStringArray:
	var said := _hint(chapter_key, value, solo)
	if said.is_empty() and not value.is_empty(): said.append(PlayerCopy.from_canonical(value, solo))
	return said

## The story's words for that line, [] for none.
static func _hint(chapter_key: String, value: String, solo: bool) -> PackedStringArray:
	var today := PlayerCopy.from_canonical(value)
	var hints: Dictionary = _of(chapter_key).get("hints", {})
	if hints.is_empty() or not _names.has(today): return PackedStringArray()
	var names: Array = _names[today]
	var name: String = names[0]
	# Two levels may say one line today and each its own in the story: then the one named after this level.
	if names.size() > 1:
		var own := _level(chapter_key).to_upper().replace("-", "_")
		var mine := names.filter(func(each: String) -> bool: return each.begins_with(own))
		if mine.is_empty(): return PackedStringArray()
		name = mine[0]
	if solo and hints.has(name + SOLO): name += SOLO
	var said: Variant = hints[name]
	return PackedStringArray((said if said is Array else [said]).map(func(step: Variant) -> String: return CastNames.fill(str(step))).filter(func(step: String) -> bool: return not step.is_empty()))

## The file's words for a chapter that has a story, else {}.
static func _of(chapter_key: String) -> Dictionary:
	if chapter_key.is_empty() or file == FILE and str(Index.data(chapter_key).get("story", "")).is_empty(): return {}
	if _read_from != file:
		_read_from = file
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
		_words = parsed if parsed is Dictionary else {}
		_names = {}
		var copy: Dictionary = (PlayerCopy as Script).get_script_constant_map()
		for name: String in _words.get("hints", {}):
			if name.ends_with(SOLO) or not copy.has(name): continue
			_names.get_or_add(CastNames.fill(PlayerCopy.from_canonical(str(copy[name]))), []).append(name)
	return _words

static func _level(chapter_key: String) -> String:
	return chapter_key.get_slice("@", 0)
