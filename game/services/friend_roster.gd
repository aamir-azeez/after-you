extends RefCounted
## Who this player is already linked with, kept from the last friends list so
## screens that never load the list (a room, the room list) can tell a friend
## from a room partner. Statuses are the list's: accepted, outgoing (a request
## this player sent) and incoming. A request sent from a room is outgoing at
## once, before the next list read confirms it.
##
## One shared instance (shared()) backs every screen; tests make their own.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const Typed = preload("res://services/typed_values.gd")
const DisplayNames = preload("res://services/display_names.gd")
const UnreadMarks = preload("res://services/unread_marks.gd")
const PATH := "user://friend_roster.json"
const VERSION := 1
const STATUSES := ["accepted", "outgoing", "incoming"]
## The most rows a friends list holds (the server's FRIEND_CAP_50 list); a few
## more entries leave room for requests sent from rooms before the next read.
const MAX_FRIENDS := 50
const MAX_ENTRIES := MAX_FRIENDS + 20

static var _shared: RefCounted = null

var path := PATH
var _scopes: Dictionary = {}
## The waiting requests the room list last said, per scope, until a friends list read replaces it (memory only).
var _hints: Dictionary = {}

static func shared() -> RefCounted:
	if _shared == null: _shared = LazyScripts.fetch("res://services/friend_roster.gd").new()
	return _shared

static func use_shared(store: RefCounted) -> void:
	_shared = store

func _init(storage_path: String = PATH) -> void:
	path = storage_path
	_load()

static func _key(server: String, owner: String) -> String:
	return DisplayNames.scope_key(server, owner)

## A player's status with this player: accepted, outgoing, incoming or "".
func status(server: String, owner: String, player: String) -> String:
	return str(_scopes.get(_key(server, owner), {}).get(player, ""))

## Whether this phone has read the friends list for this player at least once.
func known(server: String, owner: String) -> bool:
	return _scopes.has(_key(server, owner))

## Whether a friend could see this player online: a friend, or a request this player sent, which can be accepted at any time.
func may_be_seen(server: String, owner: String) -> bool:
	return _scopes.get(_key(server, owner), {}).values().any(func(value: String) -> bool: return value != "incoming")

## Whether a count of waiting requests is known: the room list said one this session, or a friends list was read.
func has_count(server: String, owner: String) -> bool:
	return _hints.has(_key(server, owner)) or known(server, owner)

## How many friend requests wait for this player: what the room list last said (it rides that read, so it
## is fresher than this list while Home is up), else the incoming rows of the last friends list read.
func incoming_count(server: String, owner: String) -> int:
	var key := _key(server, owner)
	if _hints.has(key): return int(_hints[key])
	var count := 0
	for status: Variant in _scopes.get(key, {}).values():
		if status == "incoming": count += 1
	return count

## The room list's own count of waiting requests (kept in memory; the next friends list read replaces it).
func note_incoming_count(server: String, owner: String, count: int) -> void:
	if owner.is_empty() or server.strip_edges().is_empty() or count < 0: return
	var key := _key(server, owner)
	if _hints.get(key, -1) == count: return
	_hints[key] = count
	UnreadMarks.shared().touch()

## A friends list page replaces what an earlier page said.
func take_page(server: String, owner: String, page: Dictionary) -> void:
	if owner.is_empty() or server.strip_edges().is_empty(): return
	var rows := {}
	for row: Variant in page.get("friends", []):
		if row is Dictionary and row.get("player_id") is String and row.get("status") in STATUSES: rows[row.player_id] = row.status
	_hints.erase(_key(server, owner))
	var before: Dictionary = _scopes.get(_key(server, owner), {})
	# An empty list is kept too: it says this player has no friends (known()).
	if before == rows and _scopes.has(_key(server, owner)):
		UnreadMarks.shared().touch()
		return
	# A request this player sent that is now a friend is news, once (their Friends row shows a dot).
	var marks := UnreadMarks.shared()
	if marks.key() == UnreadMarks.scope_key(server, owner):
		for player: String in rows:
			if rows[player] == "accepted" and before.get(player) == "outgoing": marks.raise("friend_accepted", player)
	_scopes[_key(server, owner)] = rows
	_save()
	marks.touch()

## A request this player just sent; the next list read confirms or replaces it.
func note_request(server: String, owner: String, player: String) -> void:
	if owner.is_empty() or player.is_empty() or server.strip_edges().is_empty(): return
	var rows: Dictionary = _scopes.get(_key(server, owner), {})
	if rows.has(player) or rows.size() >= MAX_ENTRIES: return
	rows[player] = "outgoing"
	_scopes[_key(server, owner)] = rows
	_save()

## False when the file, or a damaged copy of it kept aside, could not be changed (services/deleted_identity_stores.gd tries again).
func clear_owner(owner: String) -> bool:
	for key: String in _scopes.keys():
		if key.get_slice("|", 1) == owner: _scopes.erase(key)
	# Written even when nothing changed: a damaged file read as empty, and the
	# copy of it kept aside (AtomicFile.read_json), hold friend ids of every player here.
	var saved := _save()
	return AtomicFile.remove_unreadable(path) and saved

func _load() -> void:
	_scopes = {}
	var parsed: Variant = AtomicFile.read_json(path, func(value: Variant) -> bool: return value is Dictionary)
	if not parsed is Dictionary or not Typed.equal(parsed.get("schema_version"), VERSION) or not parsed.get("scopes") is Dictionary: return
	for key: Variant in parsed.scopes:
		var rows: Variant = parsed.scopes[key]
		if not key is String or not key.contains("|") or not rows is Dictionary: continue
		var kept := {}
		for player: Variant in rows:
			if Typed.valid_id(player) and rows[player] in STATUSES and kept.size() < MAX_ENTRIES: kept[player] = rows[player]
		_scopes[key] = kept

func _save() -> bool:
	return AtomicFile.write_text(path, JSON.stringify({"schema_version": VERSION, "scopes": _scopes}))
