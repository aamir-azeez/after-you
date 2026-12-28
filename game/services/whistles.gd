extends RefCounted
## The whistles blown on this phone (presentation/ask_elder.gd) and the hints they paid for, per server and player, in one
## small file. The server holds the real count (services/items.gd); this keeps what it last said, so a level played offline
## knows it too.
##
## Blowing one is one write: the hint is this player's from then on, and the spend waits here under a key of its own until the
## server has answered it (wardrobe_client.gd use_whistles). So a whistle is never gone without its hint, a spend sent twice is
## answered once, and one blown offline goes as soon as a menu or a level reaches the server.
##
## Hints heard are kept per run of a level ("solo|<chapter>" until it starts over, "room|<room id>") and place in it (stage and
## role): how many of that list's steps, from the first.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const Typed = preload("res://services/typed_values.gd")
const Items = preload("res://services/items.gd")
const PATH := "user://whistles.json"
const VERSION := 1
const MAX_SCOPES := 8
## Runs whose hints are kept; the one longest without a whistle goes first.
const MAX_RUNS := 64
const KEY := "^[a-f0-9]{32}$"

static var _shared: RefCounted

var path := PATH
## () -> {server, owner} of the signed-in player, or {} (Main._names_scope). A solo level replaces Main, so the player it last
## named counts there.
var scope_source: Callable
var _last := {}
## scope -> {"have": the server's last count, "waiting": [keys, oldest first], "heard": {run: {place: steps}}}
var _scopes := {}
## Keys made since the app opened and not sent yet: the receipt of any other may be an old one.
var _unsent := {}

static func shared() -> RefCounted:
	if _shared == null:
		_shared = LazyScripts.fetch("res://services/whistles.gd").new()
		Items.shared().changed.connect(_shared.note)
	return _shared

## Installs a store as the shared one (tests), or clears it with null.
static func use_shared(store: RefCounted) -> void:
	_shared = store

func _init(storage_path: String = PATH) -> void:
	path = storage_path
	_load()

func scope() -> Dictionary:
	if scope_source.is_valid():
		var value: Variant = scope_source.call()
		_last = value if value is Dictionary else {}
	return _last

static func _key(server: String, owner: String) -> String:
	return server.strip_edges().trim_suffix("/") + "|" + owner

func _entry(server: String, owner: String) -> Dictionary:
	return _scopes.get(_key(server, owner), {"have": 0, "waiting": [], "heard": {}})

func _mine() -> Dictionary:
	var player := scope()
	return _entry(str(player.server), str(player.owner)) if not player.is_empty() else _entry("", "")

## How many this player can still blow.
func count() -> int:
	var entry := _mine()
	return maxi(0, int(entry.have) - entry.waiting.size())

## How many steps of the hint at `place` this run has paid for.
func heard(run: String, place: String) -> int:
	return int(_mine().heard.get(run, {}).get(place, 0))

## Blows one for the next step there. False, with nothing changed, when none is left or it could not be written.
func blow(run: String, place: String) -> bool:
	var player := scope()
	if player.is_empty() or count() < 1: return false
	var entry := _mine().duplicate(true)
	var key := Crypto.new().generate_random_bytes(16).hex_encode()
	entry.waiting.append(key)
	var places: Dictionary = entry.heard.get(run, {})
	places[place] = int(places.get(place, 0)) + 1
	entry.heard.erase(run)
	entry.heard[run] = places
	while entry.heard.size() > MAX_RUNS: entry.heard.erase(entry.heard.keys()[0])
	if not _put(_key(str(player.server), str(player.owner)), entry): return false
	_unsent[key] = true
	return true

## The level starts over: its hints are asked for afresh.
func forget_run(run: String) -> void:
	var player := scope()
	if player.is_empty() or not _mine().heard.has(run): return
	var entry := _mine().duplicate(true)
	entry.heard.erase(run)
	_put(_key(str(player.server), str(player.owner)), entry)

# --- The server's side of it -----------------------------------------------

func waiting(server: String, owner: String) -> Array:
	return _entry(server, owner).waiting.duplicate()

## `key` is about to be sent: whether this is surely its first time.
func first_send(key: String) -> bool:
	return _unsent.erase(key)

## The server has answered `key` for good.
func settle(server: String, owner: String, key: String) -> void:
	var entry := _entry(server, owner).duplicate(true)
	if not key in entry.waiting: return
	entry.waiting.erase(key)
	_put(_key(server, owner), entry)

## The server's count changed (services/items.gd), or items went off for this player.
func note(server: String, owner: String) -> void:
	var have: int = Items.shared().count(server, owner, Items.WHISTLE)
	if int(_entry(server, owner).have) == have: return
	var entry := _entry(server, owner).duplicate(true)
	entry.have = have
	_put(_key(server, owner), entry)

## Forgets one player (account deletion).
func clear_owner(owner: String) -> bool:
	for key: String in _scopes.keys():
		if key.get_slice("|", 1) == owner: _scopes.erase(key)
	return _save() and AtomicFile.remove_unreadable(path)

# --- The file ---------------------------------------------------------------

func _put(key: String, entry: Dictionary) -> bool:
	var before := _scopes.duplicate()
	_scopes.erase(key)
	_scopes[key] = entry
	while _scopes.size() > MAX_SCOPES: _scopes.erase(_scopes.keys()[0])
	if _save(): return true
	_scopes = before
	return false

func _save() -> bool:
	return AtomicFile.write_text(path, JSON.stringify({"schema_version": VERSION, "scopes": _scopes}))

func _load() -> void:
	_scopes = {}
	var parsed: Variant = AtomicFile.read_json(path, func(value: Variant) -> bool:
		return value is Dictionary and Typed.equal(value.get("schema_version"), VERSION) and value.get("scopes") is Dictionary)
	if not parsed is Dictionary: return
	var plain := RegEx.create_from_string(KEY)
	for key: String in parsed.scopes:
		var kept: Variant = parsed.scopes[key]
		if not key.contains("|") or not kept is Dictionary or not _whole(kept.get("have")) or not kept.get("waiting") is Array or not kept.get("heard") is Dictionary: continue
		var heard_here := {}
		for run: String in kept.heard:
			if not kept.heard[run] is Dictionary: continue
			var places := {}
			for place: String in kept.heard[run]:
				if _whole(kept.heard[run][place]): places[place] = int(kept.heard[run][place])
			heard_here[run] = places
		_scopes[key] = {"have": int(kept.have), "waiting": kept.waiting.filter(func(each: Variant) -> bool: return each is String and plain.search(each) != null), "heard": heard_here}

static func _whole(value: Variant) -> bool:
	return Typed.whole_number(value) and float(value) >= 0.0
