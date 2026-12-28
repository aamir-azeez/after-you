extends Node
## What a solo level needs of Main to buy and use an item (presentation/item_buy.gd's host): Main frees itself when the level
## opens, so it hands over who is signed in, and the level gets a wardrobe client of its own. A room has Main itself.
const Index = preload("res://content/chapters/index.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const WardrobeClient = preload("res://services/wardrobe_client.gd")
const Whistles = preload("res://services/whistles.gd")
const Connectivity = preload("res://services/connectivity.gd")
const ConnectivityProbe = preload("res://services/connectivity_probe.gd")

static var _next := {}

var api := RoomsApi.new()
var _level: Node
var _scope := {}
var _client: RefCounted

## Main, about to open a level; null when the level did not open. Kept as values: nothing of Main lives on. Only with the story
## on: nothing is asked for in a level before that.
static func hand_over(main: Node) -> void:
	_next = {} if main == null or not Index.story_on() else {"scope": main._names_scope(), "base_url": main.api.base_url, "player_id": main.api.player_id, "device_token": main.api.device_token}

## The level's own, or null when nobody was signed in.
static func take(level: Node) -> Node:
	var given := _next
	_next = {}
	if given.get("scope", {}).is_empty(): return null
	var shop: Node = new()
	shop._level = level
	shop._scope = given.scope
	for field: String in ["base_url", "player_id", "device_token"]: shop.api.set(field, given[field])
	# As Main does: its answers say whether the server is reached, and while it isn't the probe asks.
	shop.api.connectivity = Connectivity.shared()
	shop.add_child(shop.api)
	var probe := ConnectivityProbe.new()
	probe.base_url = shop.api.base_url
	probe.configured = shop.api.configured()
	shop.add_child(probe)
	Connectivity.shared().changed.connect(shop._connectivity_changed)
	level.add_child(shop)
	Whistles.shared().scope_source = shop._names_scope
	return shop

func _names_scope() -> Dictionary:
	return _scope

## Back online: the whistles blown meanwhile go now, not at Home.
func _connectivity_changed(online: bool) -> void:
	if online: wardrobe_client().sync()

func wardrobe_client() -> RefCounted:
	if _client == null: _client = WardrobeClient.new(api, _names_scope)
	return _client

func _toast(line: String) -> void:
	_level._toast(line)
