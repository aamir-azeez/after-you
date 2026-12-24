extends SceneTree
## Home's Wardrobe row and Pollen chip follow what the phone knows, whatever
## order it learns it in (main.gd _refresh_home_pollen):
## - a cold start builds Home before the saved identity is read, and the
##   wardrobe file already says on, so no wardrobe change follows: the row and
##   the chip show once the identity is ready;
## - a return from a chapter builds a new Main whose wardrobe already follows
##   that player: Home's periodic refresh brings the row back;
## - a wardrobe change while another screen is up, with Home back without a
##   rebuild, is caught by the periodic refresh or a resume;
## - a failed or unreadable capabilities read keeps the row; only a read that
##   says the wardrobe is off hides it, and the next that says on shows it;
## - an idle refresh or a settled Pollen flush with nothing new keeps the same
##   chip (never a new one under a finger); a new balance makes a new one;
## - a brand new phone with no identity yet (identity_read_state MISSING) shows
##   the row too: greyed offline with the existing reason on a tap, and online a
##   tap makes its identity once (as Friends does) and opens the Wardrobe; the
##   server saying off hides the row, too many new players says why.
const Main = preload("res://main.gd")
const Storage = preload("res://services/local_save.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const RelayOnline = preload("res://services/relay_online_session.gd")
const MemoryStore = preload("res://tests/test_relay_online.gd").MemoryStore
const Connectivity = preload("res://services/connectivity.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const IdentityWait = preload("res://presentation/identity_wait.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const WardrobeFlow = preload("res://presentation/wardrobe_flow.gd")
const Secrets = preload("res://tests/test_identity_wait.gd").Secrets
const NEW_PLAYER := "NNNNNNNNNNNNNNNNNNNNNN"
const CAPABILITIES_ON := {"api_version": 2, "simulation_version": 2, "recording_version": 2, "mutations_enabled": true, "validation": "structural_client_replay_required", "chapters": [], "pollen_version": 1, "pollen_wardrobe_version": 1}
const CAPABILITIES_OFF := {"api_version": 2, "simulation_version": 2, "recording_version": 2, "mutations_enabled": true, "validation": "structural_client_replay_required", "chapters": [], "pollen_version": 1}

const SERVER := "https://home-pollen.example.test"
const ME := "pppppppppppppppppppppp"
const TOKEN := "synthetic-device-token"
const REQUEST := "probe-identity-read"

## Answers the capabilities read from a queue.
class FakeApi:
	extends Node
	var base_url := SERVER
	var player_id := ME
	var device_token := TOKEN
	var replies: Array = []
	func request_json(_method: int, _path: String, _body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		return replies.pop_front() if not replies.is_empty() else {"ok": false, "status": 0, "code": "connection_interrupted"}

var checks := 0
var failures := 0
var _files: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _path(name: String) -> String:
	var path := "user://home-pollen-%s-%s.json" % [name, Crypto.new().generate_random_bytes(6).hex_encode()]
	_files.append(path)
	return path

func _frames() -> void:
	for frame in range(4): await process_frame

func _run() -> void:
	PollenSurfaces.set_shared_for_tests(true)
	var wardrobe: RefCounted = Wardrobe.new(_path("wardrobe"))
	var wallet: RefCounted = PollenWallet.new(_path("wallet"))
	Wardrobe.use_shared(wardrobe)
	PollenWallet.use_shared(wallet)
	# What an earlier run of the app kept: the wardrobe and Pollen on, and a balance.
	wardrobe.set_enabled(SERVER, ME, true)
	wallet.set_enabled(SERVER, ME, true)
	wallet.note_wallet(SERVER, ME, {"schema_version": 1, "balance": 40, "earned": 40, "bank": 0})
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1560, 720)
	root.add_child(viewport)
	var app := await _cold_home(viewport)
	await _test_cold_start(app)
	await _test_away_from_home(app, wardrobe)
	await _test_failed_reads(app, wardrobe)
	await _test_chip_kept(app, wallet)
	# A return from a chapter: the old Main leaves following this player, a new one reads the identity again.
	app.queue_free()
	await _frames()
	_check(wardrobe.active_look() is Dictionary and Wardrobe.scope_key(SERVER, ME) == wardrobe._active, "The wardrobe still follows the player once Main leaves")
	var again := await _cold_home(viewport)
	await _test_chapter_return(again)
	again.queue_free()
	await _frames()
	await _test_new_phone(viewport)
	Connectivity.use_shared(null)
	viewport.free()
	await process_frame
	Wardrobe.use_shared(null)
	PollenWallet.use_shared(null)
	PollenSurfaces.set_shared_for_tests(null)
	await create_timer(0.15).timeout
	for path: String in _files:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	print("AFTER YOU HOME POLLEN REFRESH: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A Main whose Home is built while its saved identity is still being read,
## as _ready does (_show_home, then _load_saved_identity).
func _cold_home(viewport: SubViewport) -> Node:
	var app := Main.new()
	app.saves = Storage.new(_path("saves"))
	app.saves.data.settings.haptics = false
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.api.base_url = SERVER
	app.identity_request = REQUEST
	app.identity_loading = true
	app.identity_read_state = Main.IdentityReadState.LOADING
	app._show_home()
	await _frames()
	return app

func _row(app: Node) -> bool:
	return is_instance_valid(app.home_menu_view) and app.home_menu_view.wardrobe_button.visible

func _chip(app: Node) -> Control:
	if not is_instance_valid(app.home_menu_view) or not app.home_menu_view.pollen_slot.visible or app.home_menu_view.pollen_slot.get_child_count() == 0: return null
	var chip := app.home_menu_view.pollen_slot.get_child(0) as Control
	return chip if not chip.is_queued_for_deletion() else null

## Home's periodic refresh, as _process runs it while Home shows.
func _tick(app: Node) -> void:
	app._service_home_keepsakes(0.2)

func _test_cold_start(app: Node) -> void:
	_check(not _row(app) and _chip(app) == null, "Home built before the identity is read shows no Wardrobe row and no Pollen chip")
	app._secret_completed(REQUEST, "get", {"found": true, "value": JSON.stringify({"player_id": ME, "device_token": TOKEN})})
	_check(app._relay_identity().ready, "The saved identity is ready")
	_check(_row(app), "The Wardrobe row shows as soon as the identity is ready, with no wardrobe change after it")
	_check(_chip(app) != null, "The Pollen chip shows as soon as the identity is ready, with no wallet read after it")

## A wardrobe change while another screen is up reaches Home's row once Home
## is back, even when Home is not built again.
func _test_away_from_home(app: Node, wardrobe: RefCounted) -> void:
	app.mode = "rooms"
	wardrobe.set_enabled(SERVER, ME, false)
	app.mode = "home"
	_tick(app)
	_check(not _row(app), "The server said off while Home was away: the row hides on Home's next refresh")
	app.mode = "rooms"
	wardrobe.set_enabled(SERVER, ME, true)
	app.mode = "home"
	_tick(app)
	_check(_row(app), "The server said on again while Home was away: the row shows on Home's next refresh")
	# The same on a resume, before any periodic refresh.
	app.mode = "rooms"
	wardrobe.set_enabled(SERVER, ME, false)
	app.mode = "home"
	app.application_backgrounded = true
	app._resume_application()
	_check(not _row(app), "A resume brings Home's row up to date")
	app.mode = "rooms"
	wardrobe.set_enabled(SERVER, ME, true)
	app.mode = "home"
	_tick(app)
	_check(_row(app), "And the next refresh shows it again")

## Only an answer that says the wardrobe is off hides the row.
func _test_failed_reads(app: Node, wardrobe: RefCounted) -> void:
	var api := FakeApi.new()
	root.add_child(api)
	var session: RefCounted = RelayOnline.new(api, app._relay_identity, MemoryStore.new())
	var on := {"api_version": 2, "simulation_version": 2, "recording_version": 2, "mutations_enabled": true, "validation": "structural_client_replay_required", "chapters": [], "pollen_version": 1, "pollen_wardrobe_version": 1}
	var off := on.duplicate()
	off.erase("pollen_wardrobe_version")
	api.replies = [{"ok": false, "status": 503, "code": "server_unavailable"}]
	_check(not await session.load_capabilities(), "A failed capabilities read fails")
	_tick(app)
	_check(wardrobe.enabled(SERVER, ME) and _row(app), "A failed capabilities read keeps the row")
	api.replies = [{"ok": true, "status": 200, "data": {"api_version": 1}}]
	_check(not await session.load_capabilities(), "An unreadable capabilities answer fails")
	_tick(app)
	_check(wardrobe.enabled(SERVER, ME) and _row(app), "An unreadable capabilities answer keeps the row")
	api.replies = [{"ok": true, "status": 200, "data": off}]
	_check(await session.load_capabilities(), "A capabilities answer without the wardrobe reads")
	_check(not _row(app), "The server says the wardrobe is off: the row hides at once")
	api.replies = [{"ok": true, "status": 200, "data": on}]
	_check(await session.load_capabilities(), "A capabilities answer with the wardrobe reads")
	_check(_row(app), "The server says the wardrobe is on again: the row shows at once")
	api.free()

## An idle refresh never replaces the chip; a new balance does.
func _test_chip_kept(app: Node, wallet: RefCounted) -> void:
	var chip := _chip(app)
	_check(chip != null, "The chip shows")
	_tick(app)
	app.pollen_client.settled.emit()
	await process_frame
	_check(chip != null and _chip(app) == chip, "An idle refresh and a flush with nothing new keep the same chip")
	wallet.note_wallet(SERVER, ME, {"schema_version": 1, "balance": 45, "earned": 45, "bank": 0})
	app.pollen_client.settled.emit()
	await process_frame
	_check(_chip(app) != null and _chip(app) != chip, "A new balance makes a new chip")

## The new Main's Home was built before its identity was ready; nothing in the
## wardrobe changes when it is, and Home's periodic refresh brings the row back.
func _test_chapter_return(app: Node) -> void:
	_check(not _row(app), "The new Home is built before the identity is read")
	app.api.player_id = ME
	app.api.device_token = TOKEN
	app.identity_loading = false
	app.identity_read_state = Main.IdentityReadState.LOADED
	_tick(app)
	_check(_row(app) and _chip(app) != null, "Home's periodic refresh shows the row and the chip once the identity is ready")

## Counts the opens Home asks for; the availability is the real one.
class SpyWardrobe:
	extends WardrobeFlow
	var opened: Array[String] = []
	func show_wardrobe(from: String = "settings") -> void:
		if not available(): return
		opened.append(from)

## The transport of a phone with no identity: the identity call and the capabilities read answer, the rest is offline.
class NewPhoneApi:
	extends "res://tests/fake_rooms_api.gd"
	var identity_answers: Array = []
	var capabilities: Dictionary = {}
	func request_json(method: int, path: String, body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		calls.append({"method": method, "path": path, "body": body.duplicate(true)})
		await Engine.get_main_loop().process_frame
		if path == "/v1/identity" and not identity_answers.is_empty(): return identity_answers.pop_front()
		if path == "/v2/capabilities" and not capabilities.is_empty(): return {"ok": true, "status": 200, "data": capabilities}
		return {"ok": false, "status": 0, "code": "connection_interrupted", "error": "offline"}
	func count(path: String) -> int:
		return calls.filter(func(call: Dictionary) -> bool: return call.path == path).size()

## A phone that has never made its identity, built as Main is at launch (no friend code kept).
func _new_phone(viewport: SubViewport, identity: Array, capabilities: Dictionary) -> Node:
	Wardrobe.use_shared(Wardrobe.new(_path("new-wardrobe")))
	var app := Main.new()
	app.saves = Storage.new(_path("new-saves"))
	app.saves.data.settings.haptics = false
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.config["revenuecat_public_key"] = ""
	var api := NewPhoneApi.new()
	api.base_url = SERVER
	api.player_id = ""
	api.device_token = ""
	api.identity_answers = identity
	api.capabilities = capabilities
	app.add_child(api)
	app.api = api
	var secrets := Secrets.new()
	app.add_child(secrets)
	app.secrets = secrets
	secrets.completed.connect(app._secret_completed)
	app.identity_loading = false
	app.identity_read_state = Main.IdentityReadState.MISSING
	var spy := SpyWardrobe.new()
	spy.host = app
	app.wardrobe_flow = spy
	app._show_home()
	await _frames()
	return app

func _made() -> Dictionary:
	return {"ok": true, "status": 201, "data": {"player_id": NEW_PLAYER, "device_token": "synthetic-device-token", "recovery_code": "synthetic-recovery-code"}}

func _drop(app: Node) -> void:
	app.queue_free()
	await _frames()

## Frames until the tap's identity and first capabilities answer are through (bounded, no sleeps).
func _settle(app: Node) -> void:
	for _frame in range(600):
		if not app._answer_waiting and not app._home_identity_waiting and not app.identity_busy: break
		await process_frame
	await _frames()

func _test_new_phone(viewport: SubViewport) -> void:
	var state: RefCounted = Connectivity.new()
	state.force(false)
	Connectivity.use_shared(state)
	# Offline: the row shows greyed, a tap says why and asks nothing.
	var app := await _new_phone(viewport, [_made()], CAPABILITIES_ON)
	var api: NewPhoneApi = app.api
	var row: Button = app.home_menu_view.wardrobe_button
	_check(row.visible and OfflineHold.held(row) and row.disabled, "A new phone with no identity sees the Wardrobe row on Home, greyed offline")
	app._open_wardrobe_from_home()
	await _frames()
	_check(app.toast.text == PlayerCopy.OFFLINE_NEEDS_CONNECTION and api.count("/v1/identity") == 0 and api.count("/v2/capabilities") == 0 and app.wardrobe_flow.opened.is_empty(), "A tap on it offline says why, and makes no identity and no request")
	# Online while Home is open: the row works at once, with no restart.
	state.force(true)
	await _frames()
	_check(row.visible and not OfflineHold.held(row) and not row.disabled, "Going online un-greys the row with no restart")
	# Several quick taps: one identity, one Wardrobe.
	for _tap in range(3): app._open_wardrobe_from_home()
	await _settle(app)
	_check(api.count("/v1/identity") == 1 and app.api.player_id == NEW_PLAYER, "Several taps make exactly one identity")
	_check(app.wardrobe_flow.opened == ["home"], "and the Wardrobe opens once, from Home, after the first answer: %s" % [app.wardrobe_flow.opened])
	_check(row.visible, "The row stays once the server says the wardrobe is on")
	await _drop(app)

	# The server says the wardrobe is off for this player: the row hides and a tap says why.
	Wardrobe.use_shared(null)
	app = await _new_phone(viewport, [_made()], CAPABILITIES_OFF)
	api = app.api
	row = app.home_menu_view.wardrobe_button
	app._open_wardrobe_from_home()
	await _settle(app)
	_check(api.count("/v1/identity") == 1 and not row.visible, "The server says the wardrobe is off for a new player: the row hides")
	_check(app.toast.text == PlayerCopy.REFUSED_UNAVAILABLE and app.wardrobe_flow.opened.is_empty(), "A tap that makes the identity and finds it off says why, and opens nothing")
	await _drop(app)

	# Too many new players at this address: the existing message, no Wardrobe.
	app = await _new_phone(viewport, [{"ok": false, "status": 429, "code": IdentityWait.CODE, "retry_after_ms": 60000, "error": "old line"}], CAPABILITIES_ON)
	api = app.api
	app._open_wardrobe_from_home()
	await _settle(app)
	_check(api.count("/v1/identity") == 1 and app.toast.text == PlayerCopy.IDENTITY_TOO_MANY_NEW and app.wardrobe_flow.opened.is_empty(), "Too many new players says the existing message and opens nothing")
	await _drop(app)
