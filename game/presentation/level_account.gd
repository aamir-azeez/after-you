extends Node
## The signed-in player inside a solo level: Main frees itself when the level opens, so it hands over who is signed in and the
## level gets a way to the server of its own, for what is bought and used there (presentation/item_buy.gd's host) and for the
## names page a talk opens (display_name_flow.gd's host). A room has Main itself. Kept in memory only.
##
## A phone with no friend code yet makes one here when the player first goes to buy (ready_to_buy), quietly and through the
## same code as Main's (services/identity_create.gd), then claims the levels finished solo so their Pollen is there to spend.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const Whistles = preload("res://services/whistles.gd")
const Connectivity = preload("res://services/connectivity.gd")
const ConnectivityProbe = preload("res://services/connectivity_probe.gd")
const IdentityCreate = preload("res://services/identity_create.gd")
const IdentityWait = preload("res://presentation/identity_wait.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SECRETS := "res://services/secure_store.gd"
const POLLEN_CLIENT := "res://services/pollen_client.gd"
const ONLINE_SESSION := "res://services/relay_online_session.gd"
const PLATFORM_GAMES := "res://services/platform_games/platform_games.gd"
const KEEP_WAIT_MS := 10000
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
var secrets: Node
## Main said a friend code may be made here; the levels finished solo, to be claimed for it; one made here is not set up yet.
var _may_make := false
var _finished: Array = []
var _new_here := false
var _readying := false

## Main, about to open a level; null when the level did not open. Kept as values: nothing of Main lives on.
static func hand_over(main: Node) -> void:
	_next = {} if main == null or main.api == null else {"scope": main._names_scope(), "base_url": main.api.base_url, "player_id": main.api.player_id, "device_token": main.api.device_token}
	if not _next.is_empty() and _next.scope.is_empty() and main.has_method("quiet_identity_allowed") and main.quiet_identity_allowed():
		_next.solo = main.home_keepsakes.solo_finished_levels()

## Who is signed in, as handed over and not taken yet, for a level that only wants the name: nothing is made and no server asked.
static func handed() -> Dictionary:
	return _next.get("scope", {})

## The level's own, added under it, or null when nobody was signed in and none may be made, or it was taken already.
static func take(of: Node) -> Node:
	var given := _next
	_next = {}
	if given.get("scope", {}).is_empty() and not given.has("solo"): return null
	var account: Node = (LazyScripts.fetch("res://presentation/level_account.gd") as GDScript).new()
	account.level = of
	account._scope = given.scope
	account.player_id = str(given.player_id)
	account._may_make = given.has("solo")
	account._finished = given.get("solo", [])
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

## Signed in, with the Pollen of the levels already finished, before a buy card opens. "" to go on, else the line that says
## why not. A second tap while it runs is told so; after a lost answer the next tap takes up where this one stopped.
func ready_to_buy() -> String:
	if _readying: return PlayerCopy.MAIN_21155817127A
	_readying = true
	var why := await _make_identity() if _scope.is_empty() else ""
	if why.is_empty() and _new_here: why = await _set_up()
	_readying = false
	return why

func _make_identity() -> String:
	if not _may_make: return PlayerCopy.ITEM_PLAY_ONCE_WHISTLES
	# A friend code the Play Games or Game Center account may bring back is never replaced from here: online asks first.
	var games: Node = LazyScripts.fetch(PLATFORM_GAMES).shared(get_tree())
	if games != null and not games.nothing_to_bring_back(): return PlayerCopy.ITEM_PLAY_ONCE_WHISTLES
	if secrets == null:
		secrets = LazyScripts.fetch(SECRETS).new()
		add_child(secrets)
	if not secrets.is_available(): return PlayerCopy.ITEM_PLAY_ONCE_WHISTLES
	var response: Dictionary = await IdentityCreate.make(api, _keep_identity)
	if not response.ok:
		var code := str(response.get("code", ""))
		if code == IdentityCreate.NOT_STORED:
			_may_make = false
			return PlayerCopy.MAIN_71B742112D9F
		return PlayerCopy.IDENTITY_TOO_MANY_NEW if code == IdentityWait.CODE else str(response.get("error", PlayerCopy.ITEM_PLAY_ONCE_WHISTLES))
	_may_make = false
	_new_here = true
	player_id = api.player_id
	_scope = {"server": str(api.base_url), "owner": player_id}
	Whistles.shared().adopt(str(_scope.server), player_id)
	return ""

func _keep_identity(value: String) -> Dictionary:
	var answer := {}
	var asked := [""]
	var done := func(id: String, _operation: String, _payload: Variant) -> void:
		if id == asked[0]: answer.ok = true
	var lost := func(id: String, _operation: String, _code: Variant) -> void:
		if id == asked[0]: answer.ok = false
	secrets.completed.connect(done)
	secrets.failed.connect(lost)
	asked[0] = secrets.put_secret("player_identity", value)
	var deadline := Time.get_ticks_msec() + KEEP_WAIT_MS
	while not answer.has("ok") and Time.get_ticks_msec() < deadline: await get_tree().process_frame
	secrets.completed.disconnect(done)
	secrets.failed.disconnect(lost)
	return {"ok": answer.get("ok", false)}

## What a new friend code needs before its wallet is right, as Main does at Home: the server's offer to this player
## (services/relay_online_session.gd load_capabilities), the first clears of the levels already finished, and the wallet
## after them.
func _set_up() -> String:
	var client := wardrobe_client()
	var owner := player_id
	var session: RefCounted = LazyScripts.fetch(ONLINE_SESSION).new(api, func() -> Dictionary: return {"ready": true, "player_id": owner, "epoch": 0})
	if not await session.load_capabilities(): return str(session.last_error)
	var pollen: RefCounted = LazyScripts.fetch(POLLEN_CLIENT).new(api, _names_scope, client._transport, client.wallet)
	var levels := _finished
	pollen.solo_levels = func() -> Array: return levels
	pollen.flush()
	while pollen.sending(): await get_tree().process_frame
	await client.sync()
	var read: Dictionary = await client.refresh()
	if not read.ok: return LazyScripts.fetch("res://presentation/item_buy.gd").error_line(str(read.code))
	# A claim that got no answer goes again with the next tap (and at Home).
	_new_here = levels.any(func(level: String) -> bool: return not client.wallet.cleared(str(_scope.server), owner, "level:" + level))
	return ""

## The names page once, over the level, for a player still missing a name, only online. Returns when it has closed.
func ask_names() -> void:
	if _scope.is_empty(): return
	if names == null:
		names = LazyScripts.fetch(DISPLAY_NAME_FLOW).new(self)
		add_child(names)
	await names.ask_in_level(ui)
