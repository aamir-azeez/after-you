extends RefCounted
## The idempotency key of a purchase that has no receipt yet
## (services/wardrobe_client.gd _spend). A send that got no answer, or an app that
## closed mid send, may have been committed, so the next tap for the same request
## sends the same key and the server answers the first receipt instead of
## converting again. A refusal keeps the key too: it may come before the server looks
## the key up, or before an earlier send lands. The key goes with its receipt,
## and when 60 newer spends went out after it: the server keeps only its newest 64
## receipts, so an older key would read as a new request (backend storage-schema
## pollen_ops). Kept per server and player in one small file (atomic_file).
const LazyScripts = preload("res://services/lazy_scripts.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const PATH := "user://spend-keys.json"
const VERSION := 1
const MAX_ENTRIES := 64
## Spends sent after an unresolved one before its key is let go (the server keeps 64).
const MAX_NEWER := 60

static var _shared: RefCounted

var path := PATH
var _entries: Array = []

static func shared() -> RefCounted:
	if _shared == null: _shared = LazyScripts.fetch("res://services/spend_keys.gd").new()
	return _shared

## Installs a store as the shared one (tests), or clears it with null.
static func use_shared(store: RefCounted) -> void:
	_shared = store

func _init(storage_path: String = PATH) -> void:
	path = storage_path
	_load()

## The request's identity: what the server hashes with the key.
static func signature(kind: String, id: String, cost: int, extra: Dictionary) -> String:
	return JSON.stringify([kind, id, cost, extra], "", true)

## {key, reused}: the unresolved key for this exact request, else a new one that is
## written before the send. Every other unresolved key ages by one (a newer spend).
func key_for(server: String, owner: String, request: String, make: Callable) -> Dictionary:
	for entry: Dictionary in _entries:
		if entry.server == server and entry.owner == owner and entry.request == request:
			return {"key": entry.key, "reused": true}
	var kept: Array = []
	for entry: Dictionary in _entries:
		entry.newer = int(entry.newer) + 1
		if int(entry.newer) < MAX_NEWER: kept.append(entry)
	var key: String = make.call()
	kept.append({"server": server, "owner": owner, "request": request, "key": key, "newer": 0})
	_entries = kept.slice(maxi(0, kept.size() - MAX_ENTRIES))
	_save()
	return {"key": key, "reused": false}

## The server sent the receipt: the key is spent, a tap now is a new request.
func settle(server: String, owner: String, request: String) -> void:
	var left: Array = _entries.filter(func(entry: Dictionary) -> bool: return entry.server != server or entry.owner != owner or entry.request != request)
	if left.size() == _entries.size(): return
	_entries = left
	_save()

func unresolved(server: String, owner: String) -> int:
	return _entries.filter(func(entry: Dictionary) -> bool: return entry.server == server and entry.owner == owner).size()

## Forgets one player's keys (account deletion).
func clear_owner(owner: String) -> bool:
	_entries = _entries.filter(func(entry: Dictionary) -> bool: return entry.owner != owner)
	return _save()

func _load() -> void:
	_entries = []
	var parsed: Variant = AtomicFile.read_json(path, func(value: Variant) -> bool:
		return value is Dictionary and value.get("schema_version") == VERSION and value.get("entries") is Array)
	if not parsed is Dictionary: return
	for entry: Variant in parsed.entries:
		if entry is Dictionary and entry.get("server") is String and entry.get("owner") is String and entry.get("request") is String \
				and entry.get("key") is String and RegEx.create_from_string("^[a-f0-9]{32}$").search(entry.key) != null and (entry.get("newer") is int or entry.get("newer") is float) and int(entry.newer) >= 0 and int(entry.newer) < MAX_NEWER:
			_entries.append({"server": entry.server, "owner": entry.owner, "request": entry.request, "key": entry.key, "newer": int(entry.newer)})
	_entries = _entries.slice(maxi(0, _entries.size() - MAX_ENTRIES))

func _save() -> bool:
	return AtomicFile.write_text(path, JSON.stringify({"schema_version": VERSION, "entries": _entries}))
