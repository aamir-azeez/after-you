extends RefCounted
## Items the player holds a count of (name tags, whistles, sprout refills): the one table (content/items.json, which
## the server reads too, so a new item is one row) and a copy of what the server last said (the `items` part of
## GET /v1/pollen and of a spend receipt, backend/src/pollen/items.ts). The server holds the only real counts; nothing
## here spends or gives. Items are on only while the server sends that part, which it does only to a build that asks
## (HEADER) while it has them on. Kept per server and player, in memory only.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Typed = preload("res://services/typed_values.gd")
const PATH := "res://services/items.gd"
const TABLE := "res://content/items.json"
const HEADER := "X-AfterYou-Items: 1"
const NAME_TAG := "name_tag"
const WHISTLE := "whistle"
const SPROUT_REFILL := "sprout_refill"
const PACKS: Array[int] = [1, 5, 12]
const MAX_COUNT := 1000000

signal changed(server: String, owner: String)

static var _shared: RefCounted = null
static var _table: Dictionary = {}
var _scopes: Dictionary = {}

static func shared() -> RefCounted:
	if _shared == null: _shared = LazyScripts.fetch(PATH).new()
	return _shared

## Installs a store as the shared one (tests), or clears it with null.
static func use_shared(store: RefCounted) -> void:
	_shared = store

## The table's rows, in store order.
static func table() -> Array:
	return _file().get("items", [])

## What the one-time gift `id` holds: item id -> how many.
static func gift(id: String) -> Dictionary:
	return _file().get("gifts", {}).get(id, {})

static func _file() -> Dictionary:
	if _table.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
		if parsed is Dictionary: _table = parsed
	return _table

static func row(id: String) -> Dictionary:
	for item: Dictionary in table():
		if str(item.id) == id: return item
	return {}

static func _scope_key(server: String, owner: String) -> String:
	return server.strip_edges().trim_suffix("/") + "|" + owner

static func _count(value: Variant) -> bool:
	return Typed.whole_number(value) and float(value) >= 0.0 and float(value) <= float(MAX_COUNT)

## A wallet answer: its `items` part, or items off for this player when it has none.
func note_view(server: String, owner: String, data: Variant) -> void:
	if not data is Dictionary or owner.is_empty(): return
	if data.has("items"): _note(server, owner, data.items)
	elif _scopes.erase(_scope_key(server, owner)): changed.emit(server, owner)

## A spend receipt: its `items` part.
func note_spend(server: String, owner: String, receipt: Variant) -> void:
	if receipt is Dictionary: _note(server, owner, receipt.get("items"))

func _note(server: String, owner: String, value: Variant) -> void:
	if owner.is_empty() or not value is Dictionary or not value.get("counts") is Dictionary: return
	var counts := {}
	var prices := {}
	for item: Dictionary in table():
		var id := str(item.id)
		if not _count(value.counts.get(id)): return
		counts[id] = int(value.counts[id])
		var sent: Variant = value.get("prices", {}).get(id) if value.get("prices") is Dictionary else null
		if sent is Dictionary: prices[id] = sent
	var key := _scope_key(server, owner)
	# What the next display name costs in tags, as the server counts it (a receipt says nothing: the last read's stays).
	var tags: Variant = value.get("name_tag_cost", _scopes.get(key, {}).get("name_tag_cost", 1))
	var next := {"counts": counts, "prices": prices, "name_tag_cost": int(tags) if _count(tags) else 1}
	if _scopes.get(key) == next: return
	_scopes[key] = next
	changed.emit(server, owner)

## Whether items are on for this player.
func enabled(server: String, owner: String) -> bool:
	return _scopes.has(_scope_key(server, owner))

## How many of `id` the player holds, 0 while unknown.
func count(server: String, owner: String, id: String) -> int:
	return int(_scopes.get(_scope_key(server, owner), {}).get("counts", {}).get(id, 0))

## The name tags a display name change takes for this player now (0 or 1).
func name_tag_cost(server: String, owner: String) -> int:
	return mini(int(_scopes.get(_scope_key(server, owner), {}).get("name_tag_cost", 1)), 1)

## The price of `number` of `id`: the server's, else the table's.
func price(server: String, owner: String, id: String, number: int = 1) -> int:
	var sent: Variant = _scopes.get(_scope_key(server, owner), {}).get("prices", {}).get(id, {}).get(str(number))
	return int(sent) if _count(sent) else int(row(id).get("prices", {}).get(str(number), 0))
