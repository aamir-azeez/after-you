extends RefCounted
const Typed = preload("res://services/typed_values.gd")
## Typed share codes ("<type>-<id>") and invite links. Server IDs and API bodies are
## unchanged: format() adds the prefix for display/copy/share, parse() accepts prefixed,
## legacy unprefixed and link input and returns the bare ID for API calls.
## A friend "ID" can also be a name the server resolves to a player: a username
## (friend-thebluebeanie, services/usernames.gd) or an owner-reserved short name
## (friend-aamir); parse() returns it lowercased and the API receives it as is.
## Adding a type: add its constant to TYPES, an _id() branch and a wrong_type_message().
const PlayerCopy = preload("res://presentation/player_copy.gd")
const FRIEND := "friend"
const ROOM := "room"
## Detection order for unprefixed legacy input after the expected type.
const TYPES: Array[String] = [FRIEND, ROOM]
## Only these types are ever shared as invite links.
const LINK_TYPES: Array[String] = [FRIEND]
const LINK_BASE := "https://aamirazeez.com/after-you/link"
## Upper bound for any typed or linked input; also the input fields' max_length.
const MAX_INPUT := 256
const INVALID := "invalid"
## A username in lowercase, the friend code's form (owner-reserved short names
## have this shape too). 3 to 18 characters, so never a 22-character ID.
const ALIAS_PATTERN := "\\A[a-z0-9](?:[._-]?[a-z0-9])*\\z"
const ALIAS_MIN := 3
const ALIAS_MAX := 18
const WRONG_TYPE := "wrong_type"
# The code sits in the fragment (or the ?c= fallback); the bare /after-you path never matches.
const LINK_PATTERN := "\\A(?i:https)://(?i:aamirazeez\\.com)/after-you/link/?(?:#|\\?c=)(?<type>[a-z]+)-(?<id>[A-Za-z0-9._-]{1,64})\\z"

## Canonical bare ID for a type, or "" when raw is not a valid ID of that type.
## alias=false accepts only a real friend ID, not a short name.
static func _id(type: String, raw: String, alias: bool = true) -> String:
	match type:
		FRIEND:
			if Typed.valid_id(raw): return raw
			# Only a name is lowercased; IDs stay case-sensitive.
			var short := raw.to_lower()
			return short if alias and is_alias(short) and not _type_prefixed(short) else ""
		ROOM:
			# Legacy invitation input tolerates spaces/hyphens and lower case.
			var code := raw.replace(" ", "").replace("-", "").to_upper()
			return code if _matches(code, "\\A[A-F0-9]{20}\\z") else ""
	return ""

## "<type>-<id>" for a canonical ID, else "".
static func format(type: String, id: Variant) -> String:
	if not id is String or id.is_empty() or type not in TYPES or _id(type, id) != id: return ""
	return type + "-" + id

## Display form: the typed code when the ID is canonical, otherwise the value unchanged.
static func display(type: String, id: Variant) -> String:
	var typed := format(type, id)
	return typed if not typed.is_empty() else str(id)

static func link(type: String, id: Variant) -> String:
	var typed := format(type, id)
	return LINK_BASE + "#" + typed if type in LINK_TYPES and not typed.is_empty() else ""

## {"ok":true,"type":t,"id":bare} or {"ok":false,"error":INVALID|WRONG_TYPE,"type":detected}.
static func parse(text: Variant, expected: String) -> Dictionary:
	if not text is String or expected not in TYPES: return _fail(INVALID, "")
	var value := tidy_input(text)
	if value.is_empty() or value.length() > MAX_INPUT: return _fail(INVALID, "")
	if value.contains("://"):
		var linked := parse_link(value)
		if not linked.ok: return linked
		return linked if linked.type == expected else _fail(WRONG_TYPE, linked.type)
	# "@thebluebeanie" is the friend name thebluebeanie (only a name, never an ID).
	if expected == FRIEND and value.begins_with("@"):
		var named := value.substr(1).to_lower()
		return _ok(FRIEND, named) if is_alias(named) else _fail(INVALID, "")
	var lower := value.to_lower()
	var prefixed := ""
	for type: String in TYPES:
		if lower.begins_with(type + "-"):
			prefixed = type
			# friend- and a 15-character name is that name, not a 22-character ID
			# that happens to start with "friend-".
			var id := _id(type, value.substr(type.length() + 1))
			if not id.is_empty(): return _ok(type, id) if type == expected else _fail(WRONG_TYPE, type)
			break
	# Legacy unprefixed input: the expected type first, then any other known type.
	var legacy := _id(expected, value)
	if not legacy.is_empty(): return _ok(expected, legacy)
	for type: String in TYPES:
		# A bare word is never called a friend code here; only a real ID is.
		if type != expected and not _id(type, value, false).is_empty(): return _fail(WRONG_TYPE, type)
	return _fail(INVALID, prefixed)

## Input as typed into a code box that starts with its type's prefix ("friend-"): a pasted full code, "@name" or
## link after it never doubles the prefix ("friend-friend-xyz" is "friend-xyz"; "friend-https://..." the link).
static func tidy_input(text: String) -> String:
	var value := text.strip_edges()
	for type: String in TYPES:
		var prefix := type + "-"
		while value.to_lower().begins_with(prefix + prefix): value = value.substr(prefix.length())
		if value.to_lower().begins_with(prefix):
			var rest := value.substr(prefix.length())
			if rest.contains("://") or rest.begins_with("@"): value = rest
	return value

## Strict invite-link parser for the native bridge and pasted input.
static func parse_link(text: Variant) -> Dictionary:
	if not text is String or text.is_empty() or text.length() > MAX_INPUT: return _fail(INVALID, "")
	var found := RegEx.create_from_string(LINK_PATTERN).search(text)
	if found == null: return _fail(INVALID, "")
	var type := found.get_string("type")
	var id := _id(type, found.get_string("id")) if type in LINK_TYPES else ""
	if id.is_empty(): return _fail(INVALID, type)
	return _ok(type, id)

## True for a friend code's name part: a username in lowercase, or an
## owner-reserved short name such as "aamir".
static func is_alias(value: Variant) -> bool:
	return value is String and value.length() >= ALIAS_MIN and value.length() <= ALIAS_MAX and _matches(value, ALIAS_PATTERN)

## A name that starts like a typed code ("friend-ab"): never a username (the
## server keeps these), so a mistyped code is never read as a name.
static func _type_prefixed(value: String) -> bool:
	for type: String in TYPES:
		for symbol: String in [".", "_", "-"]:
			if value.begins_with(type + symbol): return true
	return false

static func wrong_type_message(found: String) -> String:
	match found:
		FRIEND: return PlayerCopy.SHARE_CODE_FRIEND_NOT_ROOM
		ROOM: return PlayerCopy.SHARE_CODE_ROOM_NOT_FRIEND
	return ""

## Player-facing error for a failed parse, or invalid_message when no type-specific text applies.
static func error_message(result: Dictionary, invalid_message: String) -> String:
	if result.get("error") == WRONG_TYPE:
		var text := wrong_type_message(str(result.get("type", "")))
		if not text.is_empty(): return text
	return invalid_message

static func _ok(type: String, id: String) -> Dictionary:
	return {"ok": true, "type": type, "id": id}

static func _fail(error: String, type: String) -> Dictionary:
	return {"ok": false, "error": error, "type": type}

static func _matches(value: String, pattern: String) -> bool:
	return RegEx.create_from_string(pattern).search(value) != null
