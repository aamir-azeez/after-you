extends RefCounted
## The whistles blown on this phone (presentation/ask_elder.gd) and the hints they paid for, per server and player, in one
## small file. The server holds the real count (services/items.gd); this keeps what it last said, so a level played offline
## knows it too. Until it has answered, the count is the item table's `start`, which is what the server counts for a player
## with no row. With nobody signed in yet they are kept under a local scope, which the first player signed in takes over
## (adopt()): the server still counts from its own `start` and takes what was blown, so none is granted twice.
##
## Blowing one is one write: the hint is this player's from then on, and the spend waits here under a key of its own until the
## server has answered it (wardrobe_client.gd _send_whistles). So a whistle is never gone without its hint, a spend sent twice is
## answered once, and one blown offline goes as soon as a menu or a level reaches the server.
##
## A gift (the item table's "gifts") works the other way round: give() adds it to the count at once, once per player, and it
## waits here under its key until the server has given it too, whose count has it from then on.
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
const OFF := -1

static var _shared: RefCounted

var path := PATH
## () -> {server, owner} of the signed-in player, or {} (Main._names_scope, or a solo level's own, presentation/level_account.gd).
var scope_source: Callable
## scope -> {"have": the server's last count (absent until it answers, OFF with items off), "waiting": [keys, oldest first],
## "heard": {run: {place: steps}}, "gifts": {gift id: its key, or "" once the server has given it}}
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
	var value: Variant = scope_source.call() if scope_source.is_valid() else {}
	return value if value is Dictionary else {}

static func _key(server: String, owner: String) -> String:
	return server.strip_edges().trim_suffix("/") + "|" + owner

func _entry(server: String, owner: String) -> Dictionary:
	return _scopes.get(_key(server, owner), {"waiting": [], "heard": {}, "gifts": {}})

## The key of whoever plays now: the local scope's while nobody is signed in.
func _my_key() -> String:
	var player := scope()
	return _key("", "") if player.is_empty() else _key(str(player.server), str(player.owner))

func _mine() -> Dictionary:
	var player := scope()
	return _entry(str(player.server), str(player.owner)) if not player.is_empty() else _entry("", "")

static func _held(entry: Dictionary) -> int:
	var have := int(entry.have) if entry.has("have") else int(Items.row(Items.WHISTLE).get("start", 0))
	if have == OFF: return 0
	for id: String in entry.gifts:
		if not str(entry.gifts[id]).is_empty(): have += int(Items.gift(id).get(Items.WHISTLE, 0))
	return maxi(0, have - entry.waiting.size())

## How many this player can still blow.
func count() -> int:
	return _held(_mine())

## The same for a named player (the store's row).
func left(server: String, owner: String) -> int:
	return _held(_entry(server, owner))

## How many steps of the hint at `place` this run has paid for.
func heard(run: String, place: String) -> int:
	return int(_mine().heard.get(run, {}).get(place, 0))

## Blows one for the next step there. False, with nothing changed, when none is left or it could not be written.
func blow(run: String, place: String) -> bool:
	if count() < 1: return false
	var entry := _mine().duplicate(true)
	var key := _new_key()
	entry.waiting.append(key)
	var places: Dictionary = entry.heard.get(run, {})
	places[place] = int(places.get(place, 0)) + 1
	entry.heard.erase(run)
	entry.heard[run] = places
	while entry.heard.size() > MAX_RUNS: entry.heard.erase(entry.heard.keys()[0])
	if not _put(_my_key(), entry): return false
	_unsent[key] = true
	return true

static func _new_key() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

## Gives the item table's gift `id` ("" for none), once: again changes nothing.
func give(id: String) -> void:
	if id.is_empty() or given(id): return
	var entry := _mine().duplicate(true)
	entry.gifts[id] = _new_key()
	if _put(_my_key(), entry): _unsent[entry.gifts[id]] = true

func given(id: String) -> bool:
	return _mine().gifts.has(id)

## The level starts over: its hints are asked for afresh.
func forget_run(run: String) -> void:
	if not _mine().heard.has(run): return
	var entry := _mine().duplicate(true)
	entry.heard.erase(run)
	_put(_my_key(), entry)

## A player is signed in: what was blown, heard and given before anybody was is theirs.
func adopt(server: String, owner: String) -> void:
	var local := _key("", "")
	if owner.is_empty() or not _scopes.has(local): return
	var before: Dictionary = _scopes[local]
	var entry := _entry(server, owner).duplicate(true)
	entry.waiting.append_array(before.waiting)
	entry.gifts.merge(before.gifts)
	for run: String in before.heard:
		var places: Dictionary = entry.heard.get(run, {})
		for place: String in before.heard[run]: places[place] = maxi(int(places.get(place, 0)), int(before.heard[run][place]))
		entry.heard[run] = places
	while entry.heard.size() > MAX_RUNS: entry.heard.erase(entry.heard.keys()[0])
	# One write moves them: never in both places, never in neither.
	var kept := _scopes.duplicate()
	_scopes.erase(local)
	if not _put(_key(server, owner), entry): _scopes = kept

# --- The server's side of it -----------------------------------------------

func waiting(server: String, owner: String) -> Array:
	return _entry(server, owner).waiting.duplicate()

## The gifts the server has not given yet: id -> key.
func gifts_waiting(server: String, owner: String) -> Dictionary:
	var gifts: Dictionary = _entry(server, owner).gifts.duplicate()
	for id: String in gifts.keys():
		if gifts[id] == "": gifts.erase(id)
	return gifts

## `key` is about to be sent: whether this is surely its first time.
func first_send(key: String) -> bool:
	return _unsent.erase(key)

## The server has answered `key` for good.
func settle(server: String, owner: String, key: String) -> void:
	var entry := _entry(server, owner).duplicate(true)
	var gift: Variant = entry.gifts.find_key(key)
	if gift != null: entry.gifts[gift] = ""
	elif key in entry.waiting: entry.waiting.erase(key)
	else: return
	_put(_key(server, owner), entry)

## The server's count changed (services/items.gd), or items went off for this player (none then).
func note(server: String, owner: String) -> void:
	var items: RefCounted = Items.shared()
	var have: int = items.count(server, owner, Items.WHISTLE) if items.enabled(server, owner) else OFF
	var now := _entry(server, owner)
	if now.has("have") and int(now.have) == have: return
	var entry := now.duplicate(true)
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
		if not key.contains("|") or not kept is Dictionary or (kept.has("have") and not _whole(kept.have) and not Typed.equal(kept.have, OFF)) or not kept.get("waiting") is Array or not kept.get("heard") is Dictionary: continue
		var heard_here := {}
		for run: String in kept.heard:
			if not kept.heard[run] is Dictionary: continue
			var places := {}
			for place: String in kept.heard[run]:
				if _whole(kept.heard[run][place]): places[place] = int(kept.heard[run][place])
			heard_here[run] = places
		_scopes[key] = {"waiting": kept.waiting.filter(func(each: Variant) -> bool: return each is String and plain.search(each) != null), "heard": heard_here, "gifts": {}}
		var gifts: Variant = kept.get("gifts", {})
		for id: Variant in gifts if gifts is Dictionary else {}:
			if gifts[id] is String and (gifts[id] == "" or plain.search(gifts[id]) != null): _scopes[key].gifts[str(id)] = gifts[id]
		if kept.has("have"): _scopes[key].have = int(kept.have)

static func _whole(value: Variant) -> bool:
	return Typed.whole_number(value) and float(value) >= 0.0
