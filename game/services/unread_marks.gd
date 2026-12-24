extends RefCounted
## What the player has not looked at yet: the one place behind every unread dot (kit/unread_dot.gd).
## Kept per server and player (a scope) in one small file written whole with AtomicFile, and worked
## out from local data, so a dot shows offline and costs no request.
##
## Two kinds of source, each named by a short string ("wardrobe", "chapters", "friends_accepted"):
## - a seen set: `unseen(source, current)` is what is in `current` and not yet seen. The first time
##   a source is asked with data that is `ready`, the seen set takes everything already there
##   (seeding), so an update, a new phone or a first sign-in shows no flood of dots, only what comes after.
## - raised flags: `raise(source, id)` when something happens (a friend accepted), `lower` when it is dealt with.
## A page that shows things for a while `glance`s them; `commit_glances` (leaving the page or the tab)
## marks everything glanced as seen, so a dot stays visible while the player looks at it and is gone after.
## `changed` fires once per change, so the Home dots and the open screens redraw from one signal.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const Typed = preload("res://services/typed_values.gd")
const PATH := "user://unread-marks.json"
const VERSION := 1
## Per source, the newest ids kept; older ones are forgotten (they are long gone from the lists).
const MAX_IDS := 300
const MAX_SCOPES := 12

static var _shared: RefCounted = null

## The signed-in scope as {server, owner}, or {} while signed out (main.gd sets it, like the Wardrobe's).
var scope_source: Callable
var path := PATH
var _scopes: Dictionary = {}
var _glanced: Dictionary = {}

signal changed

static func shared() -> RefCounted:
	if _shared == null: _shared = LazyScripts.fetch("res://services/unread_marks.gd").new()
	return _shared

## Installs a store as the shared one (tests), or clears it with null.
static func use_shared(store: RefCounted) -> void:
	_shared = store

func _init(storage_path: String = PATH) -> void:
	path = storage_path
	_load()

static func scope_key(server: String, owner: String) -> String:
	return server.strip_edges().trim_suffix("/") + "|" + owner

## The active scope's key, or "" while signed out.
func key() -> String:
	var value: Variant = scope_source.call() if scope_source.is_valid() else null
	if not value is Dictionary or str(value.get("server", "")).is_empty() or str(value.get("owner", "")).is_empty(): return ""
	return scope_key(str(value.server), str(value.owner))

## What is in `current` and not seen. `ready`: `current` is the full answer (a list that has loaded), so the
## first ask may seed from it; an answer that has not loaded seeds nothing and shows nothing.
func unseen(source: String, current: Array, ready: bool = true) -> Array:
	var scope := _scope(true)
	if scope.is_empty(): return []
	var seen: Variant = scope.seen.get(source)
	if not seen is Array:
		if not ready: return []
		_set_seen(scope, source, _ids(current))
		_save()
		return []
	var out: Array = []
	for id: Variant in _ids(current):
		if not seen.has(id): out.append(id)
	return out

func has_unseen(source: String, current: Array, ready: bool = true) -> bool:
	return not unseen(source, current, ready).is_empty()

func is_seen(source: String, id: Variant) -> bool:
	var scope := _scope(false)
	var seen: Variant = scope.get("seen", {}).get(source)
	return seen is Array and seen.has(str(id))

## Something an unread dot reads changed outside this service (a count, a room list): dots redraw.
func touch() -> void:
	changed.emit()

## Marks ids seen now; `changed` only when one was new.
func mark_seen(source: String, ids: Array) -> void:
	var scope := _scope(true)
	# A source nobody has asked about yet is not seeded: its first `unseen` takes everything, these ids too.
	if scope.is_empty() or ids.is_empty() or not scope.seen.has(source): return
	var seen: Array = (scope.seen.get(source, []) as Array).duplicate()
	var added := false
	for id: Variant in _ids(ids):
		if not seen.has(id):
			seen.append(id)
			added = true
	if not added: return
	_set_seen(scope, source, seen)
	_save()
	changed.emit()

# --- Raised flags -----------------------------------------------------------

func raise(source: String, id: Variant) -> void:
	var scope := _scope(true)
	var text := str(id)
	if scope.is_empty() or text.is_empty(): return
	var list: Array = (scope.raised.get(source, []) as Array).duplicate()
	if list.has(text): return
	list.append(text)
	scope.raised[source] = list.slice(maxi(0, list.size() - MAX_IDS))
	_save()
	changed.emit()

func lower(source: String, id: Variant) -> void:
	var scope := _scope(false)
	var list: Variant = scope.get("raised", {}).get(source)
	if not list is Array or not list.has(str(id)): return
	var next: Array = (list as Array).duplicate()
	next.erase(str(id))
	scope.raised[source] = next
	_save()
	changed.emit()

func lower_all(source: String) -> void:
	var scope := _scope(false)
	if (scope.get("raised", {}).get(source, []) as Array).is_empty(): return
	scope.raised[source] = []
	_save()
	changed.emit()

func raised(source: String) -> Array:
	return (_scope(false).get("raised", {}).get(source, []) as Array).duplicate()

# --- Glances ----------------------------------------------------------------

## A page shows `ids` of `source` now; they become seen at commit_glances. Nothing is written.
func glance(source: String, ids: Array) -> void:
	var list: Array = _glanced.get(source, [])
	for id: Variant in _ids(ids):
		if not list.has(id): list.append(id)
	_glanced[source] = list

## Marks everything glanced as seen (every source, or just `source`), once.
func commit_glances(source: String = "") -> void:
	var sources: Array = _glanced.keys() if source.is_empty() else [source]
	for name: Variant in sources:
		var ids: Array = _glanced.get(name, [])
		_glanced.erase(name)
		mark_seen(str(name), ids)

func glanced(source: String) -> Array:
	return (_glanced.get(source, []) as Array).duplicate()

## Forgets everything kept for a player on every server (account deletion).
func clear_owner(owner: String) -> bool:
	for scope_name: String in _scopes.keys():
		if scope_name.get_slice("|", 1) == owner: _scopes.erase(scope_name)
	_glanced.clear()
	var saved := _save()
	return AtomicFile.remove_unreadable(path) and saved

# --- Inside -----------------------------------------------------------------

static func _ids(values: Array) -> Array:
	var out: Array = []
	for value: Variant in values:
		var text := str(value)
		if not text.is_empty() and not out.has(text): out.append(text)
	return out

static func _set_seen(scope: Dictionary, source: String, ids: Array) -> void:
	scope.seen[source] = ids.slice(maxi(0, ids.size() - MAX_IDS))

func _scope(create: bool) -> Dictionary:
	var scope_name := key()
	if scope_name.is_empty(): return {}
	if not _scopes.has(scope_name):
		if not create: return {}
		if _scopes.size() >= MAX_SCOPES: _scopes.erase(_scopes.keys()[0])
		_scopes[scope_name] = {"seen": {}, "raised": {}}
	return _scopes[scope_name]

func _load() -> void:
	_scopes = {}
	var parsed: Variant = AtomicFile.read_json(path, func(value: Variant) -> bool: return value is Dictionary)
	if not parsed is Dictionary or not Typed.equal(parsed.get("schema_version"), VERSION) or not parsed.get("scopes") is Dictionary: return
	for scope_name: Variant in parsed.scopes:
		var entry: Variant = parsed.scopes[scope_name]
		if not scope_name is String or not scope_name.contains("|") or not entry is Dictionary: continue
		var kept := {"seen": {}, "raised": {}}
		for part: String in ["seen", "raised"]:
			var group: Variant = entry.get(part)
			if not group is Dictionary: continue
			for source: Variant in group:
				if source is String and group[source] is Array: kept[part][source] = _ids(group[source]).slice(0, MAX_IDS)
		_scopes[scope_name] = kept

func _save() -> bool:
	return AtomicFile.write_text(path, JSON.stringify({"schema_version": VERSION, "scopes": _scopes}))
