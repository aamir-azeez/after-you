extends Node
## The signed-in player inside a solo level: Main frees itself when the level opens, so it hands over who is signed in and the
## level gets a way to the server of its own, for what is bought and used there (presentation/item_buy.gd's host) and for the
## names page a talk opens (display_name_flow.gd's host). A room has Main itself. Kept in memory only.
##
## Buying (ready_to_buy) needs what online play needs, asked through the same code. A phone with no friend code yet makes one
## here (services/identity_create.gd), and claims the levels finished solo so their Pollen is there to spend. With a Play Games
## or Game Center service the account is signed in first, by online play's own card if the quiet check did not (a new code is
## only made once nothing of the account's could come back), and the code is linked (presentation/platform_games_flow.gd).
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
const PLATFORM_FLOW := "res://presentation/platform_games_flow.gd"
const ONLINE_GATE := "res://services/online_gate.gd"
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
## For the link: the friend code's recovery code, and the build's Play Games web client id (before there is one).
var _recovery := ""
var _web_client := ""
## The platform service once it has been handed this level (Games), and online play's cards for it.
var _service: Node
var _games: Games
var _flow: Node

## Main, about to open a level; null when the level did not open. Kept as values: nothing of Main lives on.
static func hand_over(main: Node) -> void:
	_next = {} if main == null or main.api == null else {"scope": main._names_scope(), "base_url": main.api.base_url, "player_id": main.api.player_id, "device_token": main.api.device_token}
	if not _next.is_empty():
		var identity: Variant = main.get("identity_data")
		var flow: Variant = main.get("platform_games_flow")
		_next.recovery = str(identity.get("recovery_code", "")) if identity is Dictionary else ""
		_next.web_client = str(flow.config_web_client_id()) if flow != null else ""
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
	account._recovery = str(given.get("recovery", ""))
	account._web_client = str(given.get("web_client", ""))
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

## Whether ready_to_buy has anything to wait for, so the asker can show it is working.
func set_up_needed() -> bool:
	if _scope.is_empty(): return _may_make
	if _new_here: return true
	var games := _platform()
	if games == null: return false
	if games.state == null or games.state.capability().is_empty(): return true
	return games.platform_required() and not games.linked()

## Signed in, linked where the server asks it, with the Pollen of the levels already finished, before a buy card opens. "" to
## go on, else the line that says why not. A second tap while it runs is told so; after a lost answer the next tap takes up
## where this one stopped. `behind`: the card the asker waits on; once that is gone nothing more is asked or made.
func ready_to_buy(behind: Variant = null) -> String:
	if _readying: return PlayerCopy.MAIN_21155817127A
	if _scope.is_empty() and not _may_make: return PlayerCopy.ITEM_PLAY_ONCE_WHISTLES
	if not set_up_needed(): return ""
	_readying = true
	var why := await _sign_up(behind)
	_readying = false
	return why

func _sign_up(behind: Variant) -> String:
	var games := await _join_platform()
	var why := ""
	if _scope.is_empty(): why = await _make_identity(games, behind)
	if why.is_empty() and games != null and _wanted(behind): why = await _link(games, behind)
	if why.is_empty() and _new_here and _wanted(behind): why = await _set_up()
	return why

static func _wanted(behind: Variant) -> bool:
	return typeof(behind) == TYPE_NIL or (is_instance_valid(behind) and not behind.is_queued_for_deletion())

## The Play Games or Game Center service of this phone, null on a build with none.
func _platform() -> Node:
	var games: Node = LazyScripts.fetch(PLATFORM_GAMES).shared(get_tree())
	return games if games != null and games.has_provider() else null

## Main let go of the service as the level opened: this level holds it until it closes.
func _join_platform() -> Node:
	var games := _platform()
	if games == null or _service == games: return games
	_service = games
	_games = Games.new(self)
	_flow = LazyScripts.fetch(PLATFORM_FLOW).new(self)
	_flow.service = games
	add_child(_flow)
	api.platform_required.connect(games.server_refused)
	games.attach(_games)
	# A check Main's leaving cut short starts again first.
	await get_tree().process_frame
	return games

func _exit_tree() -> void:
	if _games != null and is_instance_valid(_service): _service.detach(_games)

## What online play's cards ask of their host (platform_games_flow.gd).
func _report(report: Callable, text: String) -> void:
	if report.is_valid(): report.call(text)

func _make_identity(games: Node, behind: Variant) -> String:
	if not _may_make: return PlayerCopy.ITEM_PLAY_ONCE_WHISTLES
	if games != null:
		var refused := await _nothing_waits(games, behind)
		if not refused.is_empty() or not _wanted(behind): return refused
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
	_recovery = str(response.data.get("recovery_code", ""))
	_scope = {"server": str(api.base_url), "owner": player_id}
	Whistles.shared().adopt(str(_scope.server), player_id)
	# The server's offer read without a friend code says nothing of its account rule: read again.
	if games != null: games.server_refused()
	return ""

## Before a friend code is made: the account signed in, and no friend code of its own waiting to come back (Home offers that
## one). "" to go on, or with the card waited on gone.
func _nothing_waits(games: Node, behind: Variant) -> String:
	var answer: String = await games.before_new_identity()
	if not _wanted(behind): return ""
	if answer == "create" and games.offered() and not games.signed_in():
		if LazyScripts.fetch(ONLINE_GATE).shared().github_build(): return RoomsApi.platform_required_line()
		if games.sign_in_code in ["unavailable", "not_configured"]: return PlayerCopy.PLATFORM_GAMES_UNAVAILABLE
		var said := [""]
		if not await _flow.ask_sign_in(func(text: String) -> void: said[0] = text, false, behind):
			return said[0] if not said[0].is_empty() else RoomsApi.platform_required_line()
		answer = await games.before_new_identity()
	if answer == "offer": return PlayerCopy.PLATFORM_GAMES_BRING_BACK_FIRST % games.display_name()
	if answer == "create" and games.nothing_to_bring_back(): return ""
	return PlayerCopy.PLATFORM_GAMES_TRY_LATER

## The server's account rule, as online play asks it: signs in, links, or says why not.
func _link(games: Node, behind: Variant) -> String:
	if LazyScripts.fetch(ONLINE_GATE).shared().github_build() and games.platform_required() and not games.linked(): return RoomsApi.platform_required_line()
	var said := [""]
	if not await _flow.require_platform(func(text: String) -> void: said[0] = text, behind):
		return said[0] if not said[0].is_empty() or not _wanted(behind) else RoomsApi.platform_required_line()
	# The server's offer got no answer: whether it asks for an account is not known yet.
	if games.state != null and games.state.capability().is_empty(): return PlayerCopy.PLATFORM_GAMES_TRY_LATER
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

## What PlatformGames asks of Main (platform_games_flow.gd Account), answered by the level: it signs in and links, and never
## brings a friend code back or touches the cloud saves.
class Games extends RefCounted:
	var _of: WeakRef
	func _init(account: Node) -> void: _of = weakref(account)
	func api() -> Node:
		var account: Variant = _of.get_ref()
		return account.api if account != null else null
	func identity_state() -> String:
		var account: Variant = _of.get_ref()
		if account == null: return "busy"
		if account._scope.is_empty(): return "missing" if account._may_make else "blocked"
		return "ready" if not str(account.api.device_token).is_empty() else "blocked"
	func player_id() -> String:
		var account: Variant = _of.get_ref()
		return str(account.api.player_id) if account != null else ""
	func recovery_code() -> String:
		var account: Variant = _of.get_ref()
		return account._recovery if account != null else ""
	func config_web_client_id() -> String:
		var account: Variant = _of.get_ref()
		return account._web_client if account != null else ""
	func restore_identity(_provider: String, _key: String, _credential: Callable, _restart: bool, _same: Callable = Callable()) -> Dictionary:
		return {"ok": false, "code": "busy"}
	func has_pending_restore(_provider: String, _key: String) -> bool: return false
	func cloud_sources() -> RefCounted: return null
	func replay_sources(_index: int) -> RefCounted: return null
