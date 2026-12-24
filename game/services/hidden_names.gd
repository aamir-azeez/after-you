extends RefCounted
## Names this player reported as a bad name, hidden on this phone from then on: every screen that takes a name
## through DisplayNames.valid_remote or Usernames.valid_remote (friends, room partners, queue partners), a public
## duel's seat label, a room's duel partner, a board row's pair (presentation/leaderboard_rows.gd shown_names) and
## the player overview show the anonymous, "A player" or "Player" line instead. The server hides the
## same name for everyone once two players reported it (backend src/safety.ts, display-names.ts hideName); this
## list is only the reporter's own, immediate part. Kept by lowercase name in one small file, oldest forgotten
## past MAX_HIDDEN; DisplayNames.clear_owner clears it with the other names.
const AtomicFile = preload("res://services/atomic_file.gd")

const PATH := "user://hidden_names.json"
const MAX_HIDDEN := 50

static var path := PATH
static var _names: Array = []
static var _loaded := false

static func hide(name: String) -> void:
	var key := _key(name)
	if key.is_empty(): return
	_load()
	_names.erase(key)
	_names.append(key)
	while _names.size() > MAX_HIDDEN: _names.pop_front()
	_save()

static func has(name: Variant) -> bool:
	if not name is String or name.is_empty(): return false
	_load()
	return _names.has(_key(name))

## `name`, or `fallback` when this player hid it.
static func shown(name: String, fallback: String) -> String:
	return fallback if has(name) else name

static func clear() -> bool:
	_names = []
	_loaded = true
	return AtomicFile.remove(path)

## Tests: forgets the memory and reads `from` (or the default file) again.
static func reset(from: String = PATH) -> void:
	path = from
	_names = []
	_loaded = false

static func _key(name: String) -> String:
	return name.strip_edges().to_lower()

static func _load() -> void:
	if _loaded: return
	_loaded = true
	_names = []
	var parsed: Variant = AtomicFile.read_json(path, func(value: Variant) -> bool: return value is Array)
	if not parsed is Array: return
	for entry: Variant in parsed:
		if entry is String and not entry.is_empty() and entry.length() <= 40 and not _names.has(entry): _names.append(entry)
	while _names.size() > MAX_HIDDEN: _names.pop_front()

static func _save() -> void:
	AtomicFile.write_text(path, JSON.stringify(_names))
