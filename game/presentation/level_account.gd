extends Node
## The signed-in player inside a solo level: Main frees itself when the level opens, so it hands over who is signed in and the
## level gets a way to the server of its own, for what is bought and used there (presentation/item_buy.gd's host) and for the
## names page a talk opens (display_name_flow.gd's host). A room has Main itself. Kept in memory only.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const Whistles = preload("res://services/whistles.gd")
const Connectivity = preload("res://services/connectivity.gd")
const ConnectivityProbe = preload("res://services/connectivity_probe.gd")
const DISPLAY_NAME_FLOW := "res://presentation/display_name_flow.gd"
const WARDROBE_CLIENT := "res://services/wardrobe_client.gd"

static var _next := {}

var api := RoomsApi.new()
## The level (relay_preview.gd) and what the names page reads of it.
var level: Node
var player_id := ""
var saves: Variant
var names: Node
var soundscape: Node:
	get: return level.soundscape if is_instance_valid(level) else null
var ui: Control:
	get: return level.ui if is_instance_valid(level) else null
var _scope := {}
var _client: RefCounted

## Main, about to open a level; null when the level did not open. Kept as values: nothing of Main lives on.
static func hand_over(main: Node) -> void:
	_next = {} if main == null or main.api == null else {"scope": main._names_scope(), "base_url": main.api.base_url, "player_id": main.api.player_id, "device_token": main.api.device_token}

## Who is signed in, as handed over and not taken yet, for a level that only wants the name: nothing is made and no server asked.
static func handed() -> Dictionary:
	return _next.get("scope", {})

## The level's own, added under it, or null when nobody was signed in or it was taken already.
static func take(of: Node) -> Node:
	var given := _next
	_next = {}
	if given.get("scope", {}).is_empty(): return null
	var account: Node = (LazyScripts.fetch("res://presentation/level_account.gd") as GDScript).new()
	account.level = of
	account._scope = given.scope
	account.player_id = str(given.player_id)
	account.saves = {"data": {"settings": of.get("settings")}}
	for field: String in ["base_url", "player_id", "device_token"]: account.api.set(field, given[field])
	# As Main does: its answers say whether the server is reached, and while it isn't the probe asks.
	account.api.connectivity = Connectivity.shared()
	account.add_child(account.api)
	var probe := ConnectivityProbe.new()
	probe.base_url = account.api.base_url
	probe.configured = account.api.configured()
	account.add_child(probe)
	Connectivity.shared().changed.connect(account._connectivity_changed)
	of.add_child(account)
	Whistles.shared().scope_source = account._names_scope
	return account

func _names_scope() -> Dictionary:
	return _scope

func _toast(line: String) -> void:
	if is_instance_valid(level): level._toast(line)

## Back online: the whistles blown meanwhile go now, not at Home.
func _connectivity_changed(online: bool) -> void:
	if online: wardrobe_client().sync()

func wardrobe_client() -> RefCounted:
	if _client == null: _client = LazyScripts.fetch(WARDROBE_CLIENT).new(api, _names_scope)
	return _client

## The names page once, over the level, for a player still missing a name, only online. Returns when it has closed.
func ask_names() -> void:
	if names == null:
		names = LazyScripts.fetch(DISPLAY_NAME_FLOW).new(self)
		add_child(names)
	await names.ask_in_level(ui)
