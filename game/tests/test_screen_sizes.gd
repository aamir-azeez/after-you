extends SceneTree
## Every screen on every size of phone and tablet, measured from the UI tree
## (screen_measure.gd): nothing outside the safe area, nothing lying on top of
## something else, no cut-off text and every button taking taps over 44 points
## where its neighbours leave the room (presentation/kit/tap_reach.gd). A new screen needs one line in _screens(); a new file in
## presentation/ named like a screen fails until it has that line.
##
## --report prints every finding, sizes of the tap targets included.

const Main = preload("res://main.gd")
const Storage = preload("res://services/local_save.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const Measure = preload("res://tests/screen_measure.gd")
const Connectivity = preload("res://services/connectivity.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const DownloadMusicButton = preload("res://presentation/kit/download_music_button.gd")
const TapReach = preload("res://presentation/kit/tap_reach.gd")
## Text that is meant to end in an ellipsis where it is long: codes and
## players' names.
const TRIMMED := ["FriendRowCode", "Maya + Maya"]
const Purchases = preload("res://services/purchases.gd")
const PlatformSupport = preload("res://services/platform_support.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const WardrobeClient = preload("res://services/wardrobe_client.gd")
const Bundles = preload("res://services/pollen_bundles.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const Preview = preload("res://relay_preview.gd")
const TurnTries = preload("res://services/turn_tries.gd")
const FriendsScreen = preload("res://presentation/friends_screen.gd")
const FriendsClient = preload("res://services/friends_client.gd")
const Hub = preload("res://presentation/room_hub_screen.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const LbClient = preload("res://services/leaderboard_client.gd")
const LbScreen = preload("res://presentation/leaderboard_screen.gd")
const ProfilePage = preload("res://presentation/profile_page.gd")
const ProfileClient = preload("res://services/profile_client.gd")
const FruitsPage = preload("res://presentation/fruits_page.gd")
const BlockPopup = preload("res://presentation/block_popup.gd")
const ReportPopup = preload("res://presentation/report_popup.gd")
const DuelsScreen = preload("res://presentation/duels/duels_screen.gd")
const DuelPage = preload("res://presentation/duels/duel_page.gd")
const DuelGhostPage = preload("res://presentation/duels/duel_ghost_page.gd")
const DuelResultPage = preload("res://presentation/duels/duel_result_page.gd")
const DuelsClient = preload("res://services/duels_client.gd")
const BigScreens = preload("res://tests/test_big_screens.gd")

const PLAYER := "PPPPPPPPPPPPPPPPPPPPPP"
const MAYA := "bbbbbbbbbbbbbbbbbbbbbb"
const SUNNY := "cccccccccccccccccccccc"
const SERVER := "https://screen-sizes.example.test"
const OFFERED := ["daisy", "seashell", "straw_hat", "tide", "lantern", "lighthouse_lamp", "gold_leaf", "every_hard", "top_ten_ribbon"]
const LB_HASH := "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

class FakeStore extends Purchases:
	var sizes_offerings := {}
	func _connect_native() -> bool: return true
	func is_available() -> bool: return true
	func has_entitlement(_entitlement_id: String = "") -> bool: return false
	func has_subscription() -> bool: return false
	func fetch_offerings() -> String:
		completed.emit.call_deferred("screen-sizes-offerings", "get_offerings", sizes_offerings)
		return "screen-sizes-offerings"

class App extends Main:
	func _tester_checks_enabled() -> bool: return false
	func _tester_active() -> bool: return false
	func _relay_identity() -> Dictionary: return {"ready": true, "player_id": "PPPPPPPPPPPPPPPPPPPPPP", "epoch": 1}

class Transport extends Node:
	var base_url := "https://screen-sizes.example.test"
	var player_id := "PPPPPPPPPPPPPPPPPPPPPP"
	var device_token := "synthetic-token"
	var busy := false

class Inbox extends RefCounted:
	var rooms: Array = []
	func view() -> Dictionary: return {"rooms": rooms, "stale": false, "error": ""}
	func unread(_room: Dictionary) -> bool: return false
	func confirmed(_room: Dictionary) -> bool: return true
	func confirm_room_rendered(_version: int, _id: String) -> bool: return false
	func refresh() -> bool: return true

class Dressed extends RefCounted:
	func active_look() -> Dictionary: return {"hat": "straw_hat"}

class FakeApi extends Node:
	var replies: Dictionary = {}
	func request_json(method: int, path: String, _body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		await Engine.get_main_loop().process_frame
		var name: String = {HTTPClient.METHOD_GET: "GET", HTTPClient.METHOD_PUT: "PUT", HTTPClient.METHOD_POST: "POST"}.get(method, "?")
		return replies.get(name + " " + path, {"ok": false, "code": "not_found"}).duplicate(true)

const Registry = preload("res://services/chapter_registry.gd")

## [name, window in pixels, insets (left, top, right, bottom) in pixels, window in points].
const SIZES := [
	["568x320", Vector2i(568, 320), Vector4.ZERO, Vector2(568, 320)],
	["640x360", Vector2i(640, 360), Vector4.ZERO, Vector2(640, 360)],
	["812x375 notch", Vector2i(2436, 1125), Vector4(132, 0, 132, 63), Vector2(812, 375)],
	["2400x1080", Vector2i(2400, 1080), Vector4(96, 0, 0, 0), Vector2(800, 360)],
	["1024x768", Vector2i(2048, 1536), Vector4(0, 0, 0, 40), Vector2(1024, 768)],
	["1180x820", Vector2i(2360, 1640), Vector4(0, 0, 0, 40), Vector2(1180, 820)],
	["1366x1024", Vector2i(2732, 2048), Vector4(0, 0, 0, 40), Vector2(1366, 1024)],
]

var checks := 0
var failures := 0
var report := false
var points := 1.0
var app: Node

func _initialize() -> void:
	report = OS.get_cmdline_user_args().has("--report")
	_run.call_deferred()

func _settle(frames: int = 4) -> void:
	for i in range(frames): await process_frame

func _run() -> void:
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	var path := "user://screen-sizes-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	app = App.new()
	app.saves = Storage.new(path)
	app.saves.data.settings.merge({"sound": false, "haptics": false, "reduced_motion": true}, true)
	app.saves.flush()
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	await _settle()
	app.identity_loading = false
	for size: Array in SIZES:
		await _size(size)
		await _screens(size[0])
	app.queue_free()
	await _settle()
	await _taps()
	await _releases()
	await _neighbours()
	_screen_reads()
	_button_scripts()
	TapReach.simulate(0.0)
	SafeArea.simulate(Rect2())
	await create_timer(0.15).timeout
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	print("AFTER YOU SCREEN SIZES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

## A real press beside a small button lands on it, and never on the wrong one.
func _taps() -> void:
	await _size(SIZES[0])
	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	var hits: Array[String] = []
	for row: Array in [["upper", 200.0], ["lower", 268.0]]:
		var button := Button.new()
		button.position = Vector2(400, row[1])
		button.size = Vector2(160, 54)
		button.pressed.connect(func() -> void: hits.append(row[0]))
		layer.add_child(button)
	await _settle()
	# [height pressed, the button that takes it]: inside, above the pair, the two
	# halves of the gap between them, below, and out of reach.
	for press: Array in [[227.0, "upper"], [185.0, "upper"], [258.0, "upper"], [264.0, "lower"], [335.0, "lower"], [150.0, ""]]:
		hits.clear()
		for down: bool in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = down
			event.position = Vector2(480, press[0])
			root.push_input(event, true)
		await process_frame
		checks += 1
		var got: String = "" if hits.is_empty() else hits[0]
		if got != press[1]:
			failures += 1
			push_error("A press at %.0f went to '%s', not '%s'" % [press[0], got, press[1]])
	layer.queue_free()
	await _settle()

## A finger in the wider area counts on release too, and on a button that brings
## its own script.
func _releases() -> void:
	await _size(SIZES[0])
	TapReach.simulate(0.8)
	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	var offline: RefCounted = Connectivity.new()
	Connectivity.use_shared(offline)
	offline.force(false)
	var said: Array[String] = []
	var greyed := Button.new()
	var choice := OptionButton.new()
	var download: Button = DownloadMusicButton.new(30.0)
	var y := 100.0
	for button: Button in [greyed, choice, download]:
		button.position = Vector2(400, y)
		layer.add_child(button)
		button.size = Vector2(160, 30)
		y += 120.0
	OfflineHold.hold(greyed, func(text: String) -> void: said.append(text))
	choice.add_item("One")
	ControlTheme.choice_button(choice)
	await _settle()
	# 10 units under each 30 unit button: outside the drawing, inside 55 units.
	for button: Button in [greyed, choice]:
		for down: bool in [true, false]:
			_mouse(button.position + Vector2(80, 40), down)
		await process_frame
	_expect(said.size() == 1, "A greyed button says why when tapped in its margin")
	_expect(ControlTheme.choice_list(choice) != null, "A dropdown tapped in its margin opens")
	_expect(TapReach.takes(download, Vector2(80, 40)), "A button with its own script takes taps in the margin")
	Connectivity.use_shared(null)
	layer.queue_free()
	await _settle()

## Two buttons further apart than one reach, nearer than two, share the gap.
func _neighbours() -> void:
	TapReach.simulate(0.8)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var pair: Array[Button] = []
	for y: float in [200.0, 248.0]:
		var button := Button.new()
		button.position = Vector2(400, y)
		layer.add_child(button)
		button.size = Vector2(160, 30)
		pair.append(button)
	await _settle()
	# 18 units between them; each would grow 12.5.
	var upper := TapReach.rect(pair[0])
	var lower := TapReach.rect(pair[1])
	_expect(pair[0].position.y + upper.end.y <= pair[1].position.y + lower.position.y + 0.01, "Two neighbours' areas do not overlap")
	layer.queue_free()
	await _settle()

## Picking runs on every tap and drag motion: the screen is read once a size.
func _screen_reads() -> void:
	TapReach.simulate(0.0)
	var reads: Array[int] = [0]
	TapReach.simulate_screen(func() -> float:
		reads[0] += 1
		return 0.8)
	var button := Button.new()
	root.add_child(button)
	button.size = Vector2(30, 30)
	for x in range(20): TapReach.covers(button, Vector2(x + 25, 10))
	_expect(reads[0] == 1, "Taps and drags read the screen once, not %d times" % reads[0])
	root.size += Vector2i(2, 0)
	TapReach.covers(button, Vector2(35, 10))
	_expect(reads[0] == 2, "A resize reads the screen again")
	button.free()
	TapReach.simulate_screen(Callable())

## The autoload leaves a button's own script alone, so that script must build on
## the shared one.
func _button_scripts(folder := "res://presentation") -> void:
	for sub: String in DirAccess.get_directories_at(folder): _button_scripts(folder.path_join(sub))
	for file: String in DirAccess.get_files_at(folder):
		if not file.ends_with(".gd") or file == "tap_button.gd": continue
		var found := RegEx.create_from_string("(?m)^(class \\w+ )?extends (Button|CheckButton|CheckBox|OptionButton|MenuButton)\\b").search(FileAccess.get_file_as_string(folder.path_join(file)))
		_expect(found == null, "%s: a button script extends kit/tap_button.gd" % file)

func _expect(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(what)

func _mouse(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = at
	root.push_input(event, true)

func _size(size: Array) -> void:
	root.size = size[1]
	var insets: Vector4 = size[2]
	SafeArea.simulate(Rect2(insets.x, insets.y, size[1].x - insets.x - insets.z, size[1].y - insets.y - insets.w))
	SafeArea.poll(self)
	await _settle()
	points = (size[3] as Vector2).x / root.get_visible_rect().size.x
	TapReach.simulate(points)

func _screens(size: String) -> void:
	app._show_home()
	await _measure(size, "home", app.overlay)
	app.journey_flow.show_journey()
	await _measure(size, "play-solo", app.overlay)
	app._show_home()
	app.settings_flow.show_settings()
	await _settle()
	for id: String in app.settings_flow._rail.keys():
		app.settings_flow.show_settings(id)
		await _measure(size, "settings-" + id, app.overlay)
	app._show_home()
	app.replays_flow.show_collection()
	await _measure(size, "replays", app.overlay)
	app._show_home()
	await _settle()
	await _shop(size)
	await _social(size)
	await _duels(size)
	await _cards(size)
	for key: String in [Registry.FIRST_STEPS, Registry.RELAY]:
		await _level(size, key)

## The Wardrobe, the Pollen store and Pollen from play, on a stand-in wallet and store.
func _shop(size: String) -> void:
	var store := FakeStore.new()
	store.sizes_offerings = _offerings()
	var real_store: Node = app.purchases
	app.purchases = store
	app.add_child(store)
	app.api.player_id = PLAYER
	app.api.base_url = SERVER
	PlatformSupport.override_platform = PlatformSupport.ANDROID
	app.config.merge({"purchase_mode": "google_play", "entitlement_id": "full_journey_play", "revenuecat_public_key": "goog_synthetic_key"}, true)
	PollenSurfaces.set_shared_for_tests(true, true)
	app.pollen_play_flow.surfaces = null
	app.pollen_store_flow.surfaces = null
	Catalog.set_offered(OFFERED)
	var wallet := PollenWallet.new("user://screen-sizes-wallet.json")
	PollenWallet.use_shared(wallet)
	app.pollen_client.wallet = wallet
	wallet.set_enabled(SERVER, PLAYER, true)
	var balance := 24125.0
	wallet.note_wallet(SERVER, PLAYER, {"schema_version": 1.0, "balance": balance, "earned": balance, "bank": 11.0})
	var wardrobe := Wardrobe.new("user://screen-sizes-wardrobe.json")
	Wardrobe.use_shared(wardrobe)
	wardrobe.scope_source = app._names_scope
	wardrobe.set_enabled(SERVER, PLAYER, true, true, true)
	var view := {"schema_version": 1.0, "balance": balance, "earned": balance, "bank": 11.0, "name_price": 1000.0, "name_price_next": 1000.0,
		"bundles": {"first_gift": true, "first_gift_percent": 20.0, "spent_usd_cents": 0.0},
		"wardrobe": {"items": ["daisy"], "packs": [], "look": {"hat": "daisy"}, "look_revision": 1.0, "offered": OFFERED, "offered_packs": [], "sets": {}, "unlocked": []}}
	wardrobe.note_view(SERVER, PLAYER, view)
	var history := {"ok": true, "data": {"schema_version": 1.0, "entries": [{"kind": "clear", "amount": 1200.0, "at": 0.0, "level_id": "first-steps"}], "first_clears": [{"level_id": "relay-isles", "price": 1200.0}], "bank": {"left": 11.0, "refill": 12.0, "cap": 36.0, "tail": [{"pay": 10.0, "turns": 36.0}]}}}
	var answer := {"ok": true, "status": 200, "data": view}
	var transport := func(_method: int, path: String, _body: Dictionary) -> Dictionary:
		await process_frame
		return history if path.contains("history") else answer
	app.pollen_client._transport = transport
	app.wardrobe_flow.client = WardrobeClient.new(app.api, app._names_scope, transport)
	app._show_home()
	app.wardrobe_flow.show_wardrobe("home")
	await _measure(size, "wardrobe", app.overlay, app.wardrobe_flow.is_open())
	app.pollen_store_flow.store_ready = func() -> bool: return true
	app.pollen_store_flow.show_store("home")
	await _measure(size, "pollen-store", app.overlay, app.pollen_store_flow.is_open())
	app._show_home()
	app.pollen_play_flow.open_from_home()
	await _measure(size, "pollen-play", app.overlay, app.pollen_play_flow.is_open())
	app._show_home()
	app._clear_overlay()
	app.overlay.add_child(FruitsPage.new(app.title_font))
	await _measure(size, "fruits", app.overlay)
	PlatformSupport.override_platform = ""
	app.purchases = real_store
	store.queue_free()
	app._show_home()
	await _settle()

## Friends, a profile, the room hub, leaderboards and the safety page, on stand-in answers.
func _social(size: String) -> void:
	var api := Transport.new()
	root.add_child(api)
	var identity := func() -> Dictionary: return {"ready": true, "player_id": PLAYER, "epoch": 1}
	var friends := {"schema_version": 1, "friend_code": PLAYER, "refresh_after_seconds": 30, "shared_room": null, "friends": [
		{"player_id": MAYA, "request_id": "eeeeeeeeeeeeeeeeeeeeee", "status": "accepted", "online": true, "expires_after_seconds": 90, "join_available": true},
		{"player_id": SUNNY, "request_id": "ffffffffffffffffffffff", "status": "accepted", "online": false, "expires_after_seconds": 0, "join_available": false}]}
	var profile := {"schema_version": 1, "own": true, "display_name": "Robin", "username": null, "level": 14, "time_ticks": 86400, "duels": 63, "win_percent": 58, "full_journey_since": "2026-03",
		"best": {"first-steps": 3069, "relay-isles": 4140}, "favourite_level": "relay", "outfit": {"h": "0a1b2c3d", "ids": {"hat": "daisy"}}, "record": "rain_on_the_roof",
		"games": 214, "solo_games": 131, "xp_into_level": 40, "pollen_earned": 12480, "fruits_earned": 36}
	var request := func(_method: int, path: String, _body: Dictionary) -> Dictionary:
		return JSON.parse_string(JSON.stringify({"ok": true, "data": profile if path.contains("profile") else friends}))
	var client: RefCounted = FriendsClient.new(api, identity, request)
	await client.refresh()
	var screen: CanvasLayer = FriendsScreen.new()
	screen.client = client
	root.add_child(screen)
	await _settle()
	screen._render()
	await _measure(size, "friends", screen)
	screen.queue_free()
	var page: CanvasLayer = ProfilePage.new()
	page.client = ProfileClient.new(api, identity, request)
	page.ref = "me"
	page.chapter_keys.assign(Registry.offered_keys())
	root.add_child(page)
	await _measure(size, "profile", page)
	page.queue_free()
	var inbox := Inbox.new()
	inbox.rooms = [{"api_version": 2, "room_id": "RRRRRRRRRRRRRRRRRRRRRR", "chapter_key": Registry.FIRST_STEPS, "chapter_title": str(Registry.descriptor(Registry.FIRST_STEPS).title), "member_ids": [PLAYER, MAYA], "status": "your_turn", "revision": 3, "remote_activity_sequence": 0, "activity_at": 0, "family": "relay"}]
	var hub: CanvasLayer = Hub.new()
	hub.client = inbox
	hub.display_name = func(member: String) -> String: return "" if member == PLAYER else "Maya"
	hub.restore_choice(Registry.FIRST_STEPS, "friends")
	root.add_child(hub)
	var chapters: Array[Dictionary] = []
	for offered: String in Registry.offered_keys():
		chapters.append({"key": offered, "title": str(Registry.descriptor(offered).get("title", offered)), "stage_count": 2, "unlock_reason": ""})
	hub.set_chapters(chapters)
	await _measure(size, "room-hub", hub)
	hub.queue_free()
	var fake := FakeApi.new()
	root.add_child(fake)
	var board := Runs.board_key(Registry.LIGHTHOUSE)
	var top: Array = []
	for index in range(10):
		top.append({"rank": index + 1, "entry_id": ("%02d" % (index + 1)).repeat(16), "ticks": (198 + index * 3) * 30, "finished_on": "2026-10-20", "names": ["Finn", "Noor"], "gold_leaf": index == 0, "replay_hash": LB_HASH, "looks": [{"hat": "straw_hat"}, {"hat": "daisy"}]})
	fake.replies["GET /v1/leaderboards/" + board] = {"ok": true, "data": {"schema_version": 1, "board": board, "top": top, "checking": []}}
	fake.replies["GET /v1/leaderboards/me"] = {"ok": true, "data": {"schema_version": 1, "show_name": true}}
	var boards := LbScreen.new()
	boards.client = LbClient.new(fake, PLAYER)
	boards.player_id = PLAYER
	boards.chapter_key = Registry.LIGHTHOUSE
	boards.reduced_motion = true
	root.add_child(boards)
	await _settle(12)
	await _measure(size, "leaderboards", boards)
	boards.close()
	app._show_home()
	app._open_safety()
	await _measure(size, "safety", app.safety_screen, is_instance_valid(app.safety_screen))
	app._close_safety()
	fake.queue_free()
	api.queue_free()
	await _settle()

## The duel lobby, a duel, Race a recorded run and a result.
func _duels(size: String) -> void:
	var name_of := func(_id: Variant) -> String: return "Maya"
	var lobby := DuelsScreen.new()
	lobby.me = BigScreens.DUEL_ME
	lobby.name_of = name_of
	root.add_child(lobby)
	await _settle()
	lobby.show_lobby(DuelsClient.valid_lobby({"schema_version": 1, "party": {"partner": "AAAAAAAAAAAAAAAAAAAAAA", "intact": true, "invites_in": [], "invite_out": null},
		"duels": [BigScreens._duel("running")]}))
	await _measure(size, "duels", lobby.root)
	var duel := DuelPage.new()
	duel.me = BigScreens.DUEL_ME
	duel.name_of = name_of
	duel.view = DuelsClient.valid_view(BigScreens._duel("running"))
	var ghosts := DuelGhostPage.new()
	ghosts.chapters = [BigScreens.DUEL_BOARD]
	var result := DuelResultPage.new()
	result.me = BigScreens.DUEL_ME
	result.name_of = name_of
	result.view = DuelsClient.valid_view(BigScreens._duel("decided", {"outcome": "won", "reason": "faster", "margin_ticks": 720, "decided_ms": 9}))
	result.pay = {"turns": 6, "plain": 600, "blooms": 0, "duel": 300, "duel_percent": 50, "boost": 60, "boost_percent": 10, "total": 960}
	result.win_bonus = {"amount": 250, "counted": true, "reason": ""}
	for page: CanvasLayer in [duel, ghosts, result]:
		lobby.open_overlay(page)
		await _settle()
		if page == ghosts: ghosts.show_ghosts([{"board": BigScreens.DUEL_BOARD, "developer": 1470, "top": [{"entry_id": "e1e1e1e1e1e1e1e1e1e1e1e1e1e1e1e1", "ticks": 1400, "rank": 1, "names": null}]}])
		await _measure(size, page.page_name(), page.root)
		page.close()
		await _settle()
	lobby.close()
	await _settle()

## The cards over Home.
func _cards(size: String) -> void:
	app._show_home()
	app._show_update_gate()
	await _measure(size, "update-gate", app.overlay)
	app._show_home()
	app._open_whats_new_card()
	await _measure(size, "whats-new", app._whats_new_card, is_instance_valid(app._whats_new_card))
	if is_instance_valid(app._whats_new_card): app._whats_new_card.queue_free()
	await _settle()
	var block := BlockPopup.open(app.ui, "Maya", func() -> void: pass)
	await _measure(size, "block-popup", block)
	block.queue_free()
	var told := ReportPopup.open(app.ui, {"kind": "player", "player_id": MAYA, "name": "Maya"})
	await _measure(size, "report-popup", told, is_instance_valid(told))
	if is_instance_valid(told): told.queue_free()
	await _settle()

## A level: the turn's card, then play with the stick and buttons, then paused.
func _level(size: String, key: String) -> void:
	var game := Preview.new()
	game.chapter_key = key
	game.turn_tries = TurnTries.new("user://screen-sizes-tries.json")
	game.settings = {"sound": false, "haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false}
	root.add_child(game)
	var guard := 0
	while (game.building() or game.mode != "ready") and guard < 900:
		await process_frame
		guard += 1
	game.set_process(false)
	game.set_physics_process(false)
	await _measure(size, key + " ready", game.controls, game.mode == "ready")
	game._begin()
	for i in range(30): game.advance_input({"move_x": 0.0, "move_z": 0.0, "interact": false})
	game._update_hud(game.sim.snapshot())
	await _measure(size, key + " play", game.controls, game.mode == "play")
	game._pause()
	await _measure(size, key + " paused", game.controls, game.mode == "paused")
	game.queue_free()
	await _settle()

func _measure(size: String, screen: String, node: Node, opened: bool = true) -> void:
	await _settle()
	checks += 1
	if not opened or not is_instance_valid(node):
		failures += 1
		push_error("%s: %s did not open" % [size, screen])
		return
	var lines := Measure.findings(node, SafeArea.rect(root), points)
	if report:
		for line: String in lines: print("FINDING %s | %s | %s" % [size, screen, line])
		return
	for line: String in lines:
		if line.begins_with("tap:") or TRIMMED.any(func(name: String) -> bool: return line.begins_with("cut:") and line.contains(name)): continue
		failures += 1
		push_error("%s, %s: %s" % [size, screen, line])

static func _offerings() -> Dictionary:
	var packages: Array = []
	for row: Array in [["pinch", "$0.99", 990000], ["pouch", "$3.99", 3990000], ["jar", "$7.99", 7990000], ["basket", "$19.99", 19990000]]:
		packages.append({"id": "%s_package" % row[0], "product_id": Bundles.product(row[0], Bundles.PLAY_STORE) + ":buy", "type": "CUSTOM", "price": row[1], "price_micros": float(row[2]), "currency": "USD"})
	return {"schema_version": 1, "mode": "google_play", "current_id": "default", "offerings": [{"id": "pollen", "packages": packages}]}
