extends RefCounted
## What the characters who are not pips are called: content/cast_names.json, one entry for each by the fixed id its art, sounds
## and talk lines go by (the frog and the hanging plant are only talked about). Change a name there and it changes everywhere a
## player reads it.
##   "name": as a sentence says it ("Elder Cane", "the stamp keeper")
##   "short": as others call them ("Elder", "the keeper"); the name when it is left out
## No other player text types a name. It writes a placeholder, here for "elder":
##   {elder} the name   {elder_short} the short one   {elder_tag} the name alone, for a name tag or calling out ("Stamp keeper")
##   {Elder} and {Elder_short} the same with a capital, to start a sentence ("The stamp keeper")
## fill() puts the names in. It is already called where words are loaded: the chapter descriptors (content/chapters/index.gd),
## the talk files (services/talk_script.gd), the release notes (services/changelog.gd) and PlayerCopy.text(). A PlayerCopy line
## with a name in it that a screen uses by itself goes through it there: CastNames.fill(PlayerCopy.THE_LINE).
## test_cast_names.gd guards all of this. The story tools read the same file (claude-20261010/tools/cast_names.py), and
## scripts/release-notes.ps1 does for the release text.
const FILE := "res://content/cast_names.json"
const THE := "the "

static var _names: Dictionary = read()
## Placeholder without its braces -> the words it stands for.
static var _words: Dictionary = _worked_out(_names)

static func names() -> Dictionary:
	return _names

## Every placeholder there is, without its braces.
static func placeholders() -> Array:
	return _words.keys()

## The name on `id`'s name tag, "" for nobody in the list.
static func tag(id: String) -> String:
	return str(_words.get(id + "_tag", ""))

static func fill(text: String) -> String:
	return text.format(_words) if text.contains("{") else text

## `value` with every string inside it filled. What holds no name comes back as it is, not copied.
static func fill_all(value: Variant) -> Variant:
	if value is String: return fill(value)
	if not value is Array and not value is Dictionary: return value
	var made: Variant = value
	for at: Variant in value if value is Dictionary else range(value.size()):
		var filled: Variant = fill_all(value[at])
		if is_same(filled, value[at]): continue
		if is_same(made, value): made = value.duplicate()
		made[at] = filled
	return made

## Tests only: other names, or none ({}) to see the placeholders themselves.
static func use(other: Dictionary) -> void:
	_names = other
	_words = _worked_out(other)

static func read() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return parsed if parsed is Dictionary else {}

static func _worked_out(from: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for id: String in from:
		var full := str(from[id].name)
		var forms := {"": full, "_short": str(from[id].get("short", full)), "_tag": _capital(full.trim_prefix(THE))}
		for form: String in forms:
			result[id + form] = forms[form]
			result[_capital(id) + form] = _capital(forms[form])
	return result

static func _capital(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)
