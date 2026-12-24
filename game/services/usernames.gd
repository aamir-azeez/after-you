extends RefCounted
## Username rules on this phone, the same ones the server runs (backend
## src/usernames.ts; both read content/username_rules.json and both test
## suites check tests/fixtures/display_names/username_vectors.json).
##
## A username is 3 to 18 of A-Z a-z 0-9 . _ -, starts and ends with a letter
## or digit, never has two symbols in a row, holds at least one letter (never
## only numbers) and is not one the game keeps for itself. The word list is the
## server's alone (it answers username_refused). It is
## shown with its capitals; the friend code is friend-<the name in lowercase>.
## The server is the authority: it also says when a name is taken.
const HiddenNames = preload("res://services/hidden_names.gd")

const RULES_PATH := "res://content/username_rules.json"
const MIN_LENGTH := 3
const MAX_LENGTH := 18
## The request header that asks the server for usernames (capabilities, the
## friends list, the username routes).
const HEADER := "X-AfterYou-Usernames: 1"
const PATH := "/v1/profile/username"

static var _rules: Dictionary = {}
static var _shape: RegEx = null
static var _allowed: RegEx = null

## What is wrong with a name: "" when nothing, "length", "characters",
## "symbols", "username_numbers" (no letter in it) or "username_reserved".
## `own_alias`: the player's own short name (friend_alias), which they may take
## although the game keeps it.
static func problem(name: String, own_alias: String = "") -> String:
	if name.length() < MIN_LENGTH or name.length() > MAX_LENGTH: return "length"
	_compile()
	if _allowed.search(name) == null: return "characters"
	if _shape.search(name) == null: return "symbols"
	if numbers_only(name): return "username_numbers"
	if reserved(name) and not (not own_alias.is_empty() and name.to_lower() == own_alias): return "username_reserved"
	return ""

## Whether a name has no letter in it (digits, dots, underscores and hyphens only).
static func numbers_only(name: String) -> bool:
	for index: int in name.length():
		var code := name.unicode_at(index) | 32
		if code >= 97 and code <= 122: return false
	return true

## Whether the text holds only characters a username may hold (letters, digits, . _ -). The name card shows
## the text as typed and refuses to save while this is false.
static func characters_ok(text: String) -> bool:
	_compile()
	return _allowed.search(text) != null

## The shape alone, for a name another player or the server sent.
static func shaped(value: Variant) -> bool:
	if not value is String or value.length() < MIN_LENGTH or value.length() > MAX_LENGTH: return false
	_compile()
	return _shape.search(value) != null

## A username from the server or a friends row (which has already passed the
## server's word list), shown only when it has the shape, and not one this player
## reported as a bad name.
static func valid_remote(value: Variant) -> bool:
	return valid_own(value) and not HiddenNames.has(value)

## The same for the player's own username, which a name they once reported never hides.
static func valid_own(value: Variant) -> bool:
	return shaped(value)

## Kept for the game (username_rules.json): the fold (lowercase, symbols and
## trailing digits removed), the names inside, and the share code prefixes.
static func reserved(name: String) -> bool:
	var rules := _load()
	var lower := name.to_lower()
	var bare := lower.replace(".", "").replace("_", "").replace("-", "")
	var folded := bare
	while not folded.is_empty() and folded.unicode_at(folded.length() - 1) >= 48 and folded.unicode_at(folded.length() - 1) <= 57: folded = folded.left(-1)
	if folded in rules.get("reserved", []): return true
	for word: String in rules.get("reserved_inside", []):
		if bare.contains(word): return true
	for prefix: String in rules.get("type_prefixes", []):
		for symbol: String in [".", "_", "-"]:
			if lower.begins_with(prefix + symbol): return true
	return false

## Accented Latin letters and the plain ones they become in a username made from a name.
const ACCENTS := "àáâãäåāăąçćĉċčďđèéêëēĕėęěĝğġģĥħìíîïĩīĭįıĵķĺļľŀłñńņňòóôõöøōŏőŕŗřśŝşšţťŧùúûüũūŭůűųŵýÿŷźżž"
const PLAIN := "aaaaaaaaacccccddeeeeeeeeegggghhiiiiiiiiijklllllnnnnooooooooorrrssssttt" + "uuuuuuuuuuwyyyzzz"

## The username a display name fills in (the names page): spaces and other marks left out, one symbol at a time,
## none at either end, at most MAX_LENGTH. "" when the name holds letters a username can't spell (another script),
## so the field stays for the player to write. Save still says what is wrong with a short or taken one.
static func from_name(name: String) -> String:
	var made := ""
	for index: int in name.length():
		var character := name[index]
		var accent := ACCENTS.find(character.to_lower())
		if accent >= 0: character = PLAIN[accent] if character == character.to_lower() else PLAIN[accent].to_upper()
		var code := character.unicode_at(0)
		if (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122): made += character
		elif character in [".", "_", "-"]:
			if not made.is_empty() and not made[made.length() - 1] in [".", "_", "-"]: made += character
		elif code >= 0x80 and character.to_upper() != character.to_lower(): return ""
	made = made.left(MAX_LENGTH)
	while not made.is_empty() and made[made.length() - 1] in [".", "_", "-"]: made = made.left(-1)
	return made

## The friend code's name part: always lowercase.
static func key(name: String) -> String:
	return name.to_lower()

static func _load() -> Dictionary:
	if _rules.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(RULES_PATH))
		_rules = parsed if parsed is Dictionary else {"reserved": []}
	return _rules

static func _compile() -> void:
	if _shape != null: return
	_shape = RegEx.create_from_string("\\A[A-Za-z0-9](?:[._-]?[A-Za-z0-9])*\\z")
	_allowed = RegEx.create_from_string("\\A[A-Za-z0-9._-]*\\z")
