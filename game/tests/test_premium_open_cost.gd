extends SceneTree
## What one paid chapter open costs on a store-gated phone, from the tap on
## Home until the chapter is ready: secure-store calls, opening cards and
## chapter control layers. The secure store is a stand-in for the phone's
## native plugin, so every read Main and the chapter make is counted where it
## leaves the game.
const Main = preload("res://tests/unlocked_main.gd")
const Card = preload("res://presentation/chapter_loading_card.gd")
const Controls = preload("res://presentation/chapter_controls.gd")
const ChapterAccess = preload("res://services/chapter_access.gd")
const TesterAccess = preload("res://services/tester_access.gd")
const NativeBridge = preload("res://services/native_bridge.gd")
const PlatformSupport = preload("res://services/platform_support.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Storage = preload("res://services/local_save.gd")
const Proofs = preload("res://services/journey_proofs.gd")
const AccessTests = preload("res://tests/test_chapter_access.gd")
const Session = preload("res://services/relay_online_session.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const BASE := "https://test.example.invalid"
const OWNER := "TTTTTTTTTTTTTTTTTTTTTT"
const TOKEN := "DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD"
const CHAPTER := "rolling-home@2"
const SCENE := "res://rolling_home_v2.tscn"
## The pinned cost of one open behind Main's opening card.
const OPEN_COST := {"main_reads": 0, "chapter_reads": 0, "cards": 1, "controls": 1}
## One full read of the saved receipt: the identity twice around the receipt.
const FULL_READ := 5

var checks := 0
var failures := 0
var native: FakeNative
var counts := {}
## The store the chapter's admission asks, when a test answers it.
var store: Node
var paths: Array[String] = []

## The native secure store: answers on the next idle moment, as the plugin does.
class FakeNative extends Object:
	signal secure_result(request_id: String, operation: String, payload_json: String)
	signal secure_error(request_id: String, operation: String, code: String)
	var values: Dictionary = {}
	var calls: Array[String] = []
	## Who is calling: "main" until the chapter scene enters the tree.
	var caller := "main"
	## While true, a tester receipt read waits for release(): a test decides when Home's read ends.
	var holding := false
	var held: Array = []
	func secure_get(name: String, request_id: String) -> void:
		calls.append(caller + ": get " + name)
		var answer := [request_id, "get", JSON.stringify({"found": values.has(name), "value": values.get(name)})]
		if holding and name.begins_with("tester_"): held.append(answer)
		else: secure_result.emit.call_deferred(answer[0], answer[1], answer[2])
	func release() -> void:
		holding = false
		for answer: Array in held: secure_result.emit.call_deferred(answer[0], answer[1], answer[2])
		held.clear()
	func secure_put(name: String, value: String, request_id: String) -> void:
		calls.append(caller + ": put " + name)
		values[name] = value
		secure_result.emit.call_deferred(request_id, "put", JSON.stringify({"stored": true}))
	func secure_remove(name: String, request_id: String) -> void:
		calls.append(caller + ": remove " + name)
		values.erase(name)
		secure_result.emit.call_deferred(request_id, "remove", JSON.stringify({"removed": true}))

## A server whose answers wait while `hold` is on: Home's capabilities read on a slow network at launch.
class HeldApi extends Node:
	signal release
	var player_id := OWNER
	var device_token := TOKEN
	var base_url := BASE
	var hold := false
	func configured() -> bool: return true
	func request_json(_method: int, path: String, _body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		while hold: await release
		if path == "/v2/capabilities": return {"ok": true, "status": 200, "data": {"api_version": 2, "recording_version": 2, "simulation_version": 2, "mutations_enabled": true, "validation": "structural_client_replay_required", "chapters": []}}
		return {"ok": false, "status": 404, "code": "not_found"}

class SessionStore extends RefCounted:
	var values: Dictionary = {}
	func load_scope(scope: String) -> Dictionary: return {"ok": true, "found": values.has(scope), "value": values.get(scope, {}).duplicate(true)}
	func save_scope(scope: String, value: Dictionary) -> Dictionary:
		values[scope] = value.duplicate(true)
		return {"ok": true}

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	Card.costs_path = "user://chapter-open-times-cost-%s.json" % Crypto.new().generate_random_bytes(4).hex_encode()
	var proofs_before := Proofs.directory
	Proofs.directory = "user://journey-proofs-cost-%s" % Crypto.new().generate_random_bytes(4).hex_encode()
	native = FakeNative.new()
	Engine.register_singleton(NativeBridge.ANDROID, native)
	native.values["player_identity"] = JSON.stringify({"player_id": OWNER, "device_token": TOKEN})
	node_added.connect(_counted)
	await _tester_open()
	await _tap_during_capabilities_read()
	await _cold_tap()
	await _store_unavailable()
	await _buyer_open()
	await _cover_leaves()
	await _back_while_covered()
	await _background_while_covered()
	await _hand_over_rules()
	node_added.disconnect(_counted)
	PlatformSupport.override_platform = ""
	Engine.unregister_singleton(NativeBridge.ANDROID)
	native.free()
	_remove_saves()
	if DirAccess.dir_exists_absolute(Proofs.directory):
		for name: String in DirAccess.get_files_at(Proofs.directory): DirAccess.remove_absolute(ProjectSettings.globalize_path(Proofs.directory.path_join(name)))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Proofs.directory))
	Proofs.directory = proofs_before
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Card.costs_path))
	await create_timer(0.15).timeout
	print("PREMIUM OPEN COST: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A tester whose grant Main read at startup taps a paid chapter on Home.
func _tester_open() -> void:
	_check(Registry.solo_scene(CHAPTER) == SCENE and Registry.descriptor(CHAPTER).premium, "Fixture: the chapter is a paid one opened in its own scene")
	native.values[TesterAccess._scope(BASE, OWNER, TOKEN)] = _envelope()
	var app := await _home()
	if app == null: return
	_check(app._tester_active(), "Fixture: Main read the saved tester grant at startup")
	var opened := await _measure(func(): app.journey_flow.open_solo_chapter(CHAPTER))
	var screen: Node = current_scene
	_check(opened.ready and screen.admission.is_granted() and screen.admission.reason == "tester", "The tester's chapter opens to its ready card through tester admission")
	_check(_same(opened, OPEN_COST), "One tester open costs %s (pinned %s)" % [_cost(opened), OPEN_COST])
	print("TESTER OPEN: %s, %d frames" % [_cost(opened), opened.frames])
	await _leave_chapter()

## A tap on a paid chapter while Home's capabilities read is out (the launch
## read, services/capabilities_refresh.gd) finds the room session busy with
## that read: the open waits for it on its opening card, never says busy and
## never opens under it, then opens once the read lands, with no second tap.
func _tap_during_capabilities_read() -> void:
	var app := await _home()
	if app == null: return
	var held := HeldApi.new()
	held.hold = true
	root.add_child(held)
	app.relay_session = Session.new(held, app._relay_identity, SessionStore.new())
	app._read_capabilities_now()
	_check(app.relay_session.busy() and app.relay_session.reading_capabilities_only(), "Fixture: Home's capabilities read is out and holds the room session")
	var seen := {"busy_toast": false, "early": false, "card": true}
	# The chapter takes Main's place, so the frames after look Main up rather than keep it.
	var home := {"app": app}
	var hold_frames := 200
	var each_frame := func(frame: int) -> void:
		if not held.hold: return
		if is_instance_valid(home.app) and home.app.toast.visible and home.app.toast.text == PlayerCopy.MAIN_A776CD47C8D9: seen.busy_toast = true
		if native.caller == "chapter": seen.early = true
		if root.get_node_or_null("ChapterLoadingCard") == null: seen.card = false
		if frame >= hold_frames:
			held.hold = false
			held.release.emit()
	var opened := await _measure(func(): app.journey_flow.open_solo_chapter(CHAPTER), Callable(), each_frame)
	_check(not seen.busy_toast and seen.card and not seen.early, "While the read is out the tap waits on its opening card, with no busy toast and no chapter yet: %s" % seen)
	_check(opened.ready and opened.frames > hold_frames and current_scene.admission.reason == "tester", "Once the read lands the same tap opens the chapter (%s, %d frames)" % [_cost(opened), opened.frames])
	_check(_same(opened, OPEN_COST), "An open that waited for the read costs %s (pinned %s)" % [_cost(opened), OPEN_COST])
	held.free()
	await _leave_chapter()

## A tap made while Home is still reading the saved receipt waits on the
## opening card, and the chapter still takes Main's read.
func _cold_tap() -> void:
	var app := await _home(false)
	if app == null: return
	_check(app.tester_access.cache_checking, "Fixture: Home is still reading the saved receipt")
	var cards: Array = []
	var opened := await _measure(func():
		app.journey_flow.open_solo_chapter(CHAPTER)
		var card: Node = root.get_node_or_null("ChapterLoadingCard")
		cards.append(card != null and card.visible)
		native.release())
	_check(cards == [true], "The tap puts the opening card up at once, before the receipt read ends")
	_check(opened.ready and opened.chapter_reads == 0 and current_scene.admission.reason == "tester", "The chapter takes Main's read made during the tap (%s)" % _cost(opened))
	print("COLD TAP: %s, %d frames" % [_cost(opened), opened.frames])
	await _leave_chapter()

## A player without a tester grant: Main's read found none, so the chapter goes
## straight to the store check (a GitHub build's store answers "unavailable").
func _store_unavailable() -> void:
	native.values.erase(TesterAccess._scope(BASE, OWNER, TOKEN))
	var app := await _home()
	if app == null: return
	_check(not app._tester_active() and app.tester_access.cache_loaded_for(BASE, OWNER, TOKEN), "Fixture: Main read that there is no tester grant")
	var opened := await _measure(func(): app._open_chapter_preview(SCENE), func(screen: Node): return screen.mode == "access" and screen.admission.state == "hold")
	var screen: Node = current_scene
	_check(not screen._prepared and screen.admission.reason == "provider_unavailable", "Without a grant the chapter holds on the store check, never admitted")
	_check(_same(opened, OPEN_COST), "One open the store cannot confirm costs %s (pinned %s)" % [_cost(opened), OPEN_COST])
	print("STORE UNAVAILABLE: %s, %d frames" % [_cost(opened), opened.frames])
	native.calls.clear()
	screen.admission.check_access(true)
	var deadline := Time.get_ticks_msec() + 5000
	while screen.admission.state == "checking" and Time.get_ticks_msec() < deadline: await process_frame
	_check(native.calls.size() == FULL_READ and screen.admission.state == "hold", "Check again reads the saved receipt again in full (%d calls)" % native.calls.size())
	await _leave_chapter()

## A buyer: the store answers "entitled" a few frames after the chapter asks,
## while Main's opening card still covers the chapter.
func _buyer_open() -> void:
	var app := await _home()
	if app == null: return
	store = _store()
	var asked := [-1]
	var answer := func(frame: int):
		if asked[0] < 0 and store.requests.size() == 1: asked[0] = frame
		elif asked[0] >= 0 and frame == asked[0] + 3: store.answer(store.requests[0], true)
	var opened := await _measure(func(): app._open_chapter_preview(SCENE), Callable(), answer)
	var screen: Node = current_scene
	_check(opened.ready and screen.admission.reason == "purchase" and store.requests.size() == 1, "The buyer's chapter opens to its ready card on the store's answer")
	_check(_same(opened, OPEN_COST), "One buyer open costs %s (pinned %s)" % [_cost(opened), OPEN_COST])
	print("BUYER OPEN: %s, %d frames" % [_cost(opened), opened.frames])
	store = null
	await _leave_chapter()

## When Main's card goes while the store check is still out, the access card
## shows the check at once; a grant then opens the chapter behind its own card.
func _cover_leaves() -> void:
	var app := await _home()
	if app == null: return
	var screen := await _covered_open(app)
	if screen == null: return
	var card: Node = root.get_node_or_null("ChapterLoadingCard")
	if card != null: card.cancel()
	await process_frame
	_check(screen.mode == "access" and is_instance_valid(screen.controls) and screen.admission.state == "checking", "Once the card has gone the access card shows the check")
	store.answer(store.requests[0], true)
	var deadline := Time.get_ticks_msec() + 20000
	while not (screen._prepared and screen.mode == "ready" and root.get_node_or_null("ChapterLoadingCard") == null) and Time.get_ticks_msec() < deadline: await process_frame
	_check(screen._prepared and screen.mode == "ready" and counts.cards == 2, "The grant then opens the chapter behind its own card")
	store = null
	await _leave_chapter()

## Back while the store check is out under Main's card returns to Home, takes
## the card with it and times nothing.
func _back_while_covered() -> void:
	var app := await _home()
	if app == null: return
	var screen := await _covered_open(app)
	if screen == null: return
	screen.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	PlatformSupport.override_platform = ""
	var deadline := Time.get_ticks_msec() + 20000
	while (is_instance_valid(screen) or current_scene == null or current_scene.scene_file_path != "res://main.tscn" or root.get_node_or_null("ChapterLoadingCard") != null) and Time.get_ticks_msec() < deadline: await process_frame
	_check(not is_instance_valid(screen) and current_scene != null and current_scene.scene_file_path == "res://main.tscn", "Back under Main's card returns to Home")
	_check(root.get_node_or_null("ChapterLoadingCard") == null and Card.last_cost_usec(SCENE) == Card.SHOW_AFTER_USEC, "The card goes with it and the open left early is not timed")
	store = null
	await _leave_chapter()

## Going to the background under Main's card holds on the access card; coming
## back checks access again from the start, with a full read of the receipt.
func _background_while_covered() -> void:
	var app := await _home()
	if app == null: return
	var screen := await _covered_open(app)
	if screen == null: return
	screen.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_check(screen.mode == "access" and is_instance_valid(screen.controls) and screen.admission.reason == "backgrounded" and not screen.building(), "The background holds the chapter on its access card")
	native.calls.clear()
	screen.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	var deadline := Time.get_ticks_msec() + 5000
	while store.requests.size() < 2 and Time.get_ticks_msec() < deadline: await process_frame
	_check(native.calls.size() == FULL_READ and store.requests.size() == 2 and screen.admission.state == "checking", "Coming back reads the saved receipt in full and asks the store again (%d calls)" % native.calls.size())
	store = null
	await _leave_chapter()

## A buyer's open, its store check still out under Main's opening card.
func _covered_open(app: Node) -> Node:
	store = _store()
	Card._record(SCENE, Card.SHOW_AFTER_USEC)
	PlatformSupport.override_platform = PlatformSupport.ANDROID
	counts = {"cards": 0, "controls": 0}
	app._open_chapter_preview(SCENE)
	var deadline := Time.get_ticks_msec() + 20000
	while (current_scene == null or current_scene.scene_file_path != SCENE or store.requests.is_empty()) and Time.get_ticks_msec() < deadline: await process_frame
	var screen: Node = current_scene
	var covered: bool = screen.scene_file_path == SCENE and root.get_node_or_null("ChapterLoadingCard") != null and screen.building() and not is_instance_valid(screen.controls)
	_check(covered, "Under Main's card the store check draws nothing and keeps the card up")
	return screen if covered else null

## Main's read reaches only the scene it opened, at the same API, for the
## identity that read it.
func _hand_over_rules() -> void:
	var scene := SCENE
	ChapterAccess.hand_over(scene, BASE, true)
	_check(ChapterAccess._take_hand_over("res://a_house_for_two_v2.tscn", BASE).is_empty() and ChapterAccess._take_hand_over(scene, BASE).is_empty(), "Another scene's claim drops the hand-off unused")
	ChapterAccess.hand_over(scene, "https://other.example.invalid", true)
	_check(ChapterAccess._take_hand_over(scene, BASE).is_empty(), "A read for another API is never used")
	ChapterAccess.hand_over(scene, BASE, true)
	_check(ChapterAccess._take_hand_over(scene, BASE).get("granted") == true and ChapterAccess._take_hand_over(scene, BASE).is_empty(), "The hand-off is used once")
	ChapterAccess.hand_over(scene, BASE, true)
	await process_frame
	await process_frame
	_check(ChapterAccess._take_hand_over(scene, BASE).is_empty(), "A hand-off no scene change took in time is never used")
	native.values[TesterAccess._scope(BASE, OWNER, TOKEN)] = _envelope()
	var app := await _home()
	if app == null: return
	app._hand_over_tester_check(scene)
	_check(ChapterAccess._take_hand_over(scene, BASE).get("granted") == true, "Main hands over its read for the identity in use")
	app._invalidate_relay_identity()
	app._hand_over_tester_check(scene)
	_check(ChapterAccess._take_hand_over(scene, BASE).is_empty(), "After an identity change Main hands over nothing; the scene reads the receipt itself")
	await app._load_cached_tester()
	app._hand_over_tester_check(scene)
	_check(ChapterAccess._take_hand_over(scene, BASE).get("granted") == true, "Fixture: Main read the receipt again for the identity now in use")
	var erased: Dictionary = await app.tester_access.erase_binding(BASE, OWNER, TOKEN)
	app._hand_over_tester_check(scene)
	_check(erased.get("ok") == true and ChapterAccess._take_hand_over(scene, BASE).is_empty(), "After the receipt is erased Main hands over nothing")
	root.remove_child(app)
	app.queue_free()
	current_scene = null
	for _frame in range(4): await process_frame

## Home with a saved identity on a phone, its startup receipt read finished.
func _home(read_finished: bool = true) -> Node:
	PlatformSupport.override_platform = ""
	native.holding = not read_finished
	var app: Node = Main.new()
	var path := "user://test-premium-cost-%d.json" % Time.get_ticks_usec()
	paths.append(path)
	app.saves = Storage.new(path)
	app.tester_access_factory = func(): return TesterAccess.new()
	root.add_child(app)
	current_scene = app
	# Main's notification binding read is startup work that lands whenever the
	# network is first idle, never an open's: answer it without the secure store
	# so every count here is only the reads it measures.
	app.turn_notifications._read_binding = func() -> Dictionary: return {"ok": true, "value": {}}
	app.api.base_url = BASE
	var deadline := Time.get_ticks_msec() + 10000
	if not read_finished:
		# Home's receipt read is held open until the tap (FakeNative.release).
		while not (app.tester_access.cache_checking and native.held.size() > 0 and not app._chapter_open_busy()) and Time.get_ticks_msec() < deadline: await process_frame
		_check(not app._chapter_open_busy(), "Fixture: Home's startup work is done before the tap")
		return app
	while (app._tester_context().is_empty() or app.tester_access.cache_checked_context != app._tester_context()) and Time.get_ticks_msec() < deadline:
		await process_frame
	if app.tester_access.cache_checked_context.is_empty():
		_check(false, "Fixture: Home finished its startup receipt read")
		return null
	# An open made while Home's startup refresh runs is refused with a toast: tap only once it is done.
	while app._chapter_open_busy() and Time.get_ticks_msec() < deadline: await process_frame
	_check(not app._chapter_open_busy(), "Fixture: Home's startup work is done before the tap")
	await process_frame
	return app

## Runs one open from its tap and counts its costs until the chapter is
## settled (ready, or `settled` says so) and the opening card has gone.
## `each_frame`, when given, runs every frame with the frame's number.
func _measure(tap: Callable, settled: Callable = Callable(), each_frame: Callable = Callable()) -> Dictionary:
	# The card shows, as on a chapter's first open on a phone.
	Card._record(SCENE, Card.SHOW_AFTER_USEC)
	PlatformSupport.override_platform = PlatformSupport.ANDROID
	counts = {"cards": 0, "controls": 0}
	native.calls.clear()
	native.caller = "main"
	var main_reads := 0
	var frames := 0
	tap.call()
	var deadline := Time.get_ticks_msec() + 20000
	var done := false
	while Time.get_ticks_msec() < deadline:
		await process_frame
		frames += 1
		if each_frame.is_valid(): each_frame.call(frames)
		var screen: Node = current_scene
		if native.caller != "chapter" or not is_instance_valid(screen) or root.get_node_or_null("ChapterLoadingCard") != null: continue
		if settled.is_valid(): done = settled.call(screen)
		else: done = screen._prepared and screen.mode == "ready" and not screen.building()
		if done: break
	for call: String in native.calls:
		if call.begins_with("main:"): main_reads += 1
	return {"main_reads": main_reads, "chapter_reads": native.calls.size() - main_reads, "cards": counts.cards, "controls": counts.controls, "frames": frames, "ready": done}

func _counted(node: Node) -> void:
	if node.get_script() == Card: counts.cards = int(counts.get("cards", 0)) + 1
	elif node.get_script() == Controls: counts.controls = int(counts.get("controls", 0)) + 1
	# The chapter reads the API address from the build's config, which a test copy leaves empty.
	elif node.get_script() == ChapterAccess:
		node.api_base_url = BASE
		if store != null: node.purchase_service_factory = func(): return store
	if node.scene_file_path == SCENE: native.caller = "chapter"

func _leave_chapter() -> void:
	PlatformSupport.override_platform = ""
	var screen: Node = current_scene
	if is_instance_valid(screen):
		root.remove_child(screen)
		screen.queue_free()
	current_scene = null
	for _frame in range(4): await process_frame

func _store() -> Node:
	var value: Node = AccessTests.Store.new()
	value._configuration = {"purchase_mode": "google_play", "entitlement_id": "full_journey_play"}
	return value

func _envelope() -> String:
	var receipt := {"schema_version": 1, "granted": true, "access_source": "tester_grant", "entitlement": "full_journey", "player_id": OWNER, "granted_at": "2026-01-01T00:00:00.000Z"}
	return JSON.stringify({"schema_version": 1, "authority": BASE, "player_id": OWNER, "credential_hash": TOKEN.sha256_text(), "receipt": receipt})

func _remove_saves() -> void:
	var saved: Array[String] = paths.duplicate()
	saved.append(str(Registry.descriptor(CHAPTER).get("local_path", "")))
	for path: String in saved:
		if path.is_empty(): continue
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))

static func _same(measured: Dictionary, pinned: Dictionary) -> bool:
	for key: String in pinned:
		if measured.get(key) != pinned[key]: return false
	return true

static func _cost(measured: Dictionary) -> String:
	return "%d Main reads, %d chapter reads, %d cards, %d control layers" % [measured.main_reads, measured.chapter_reads, measured.cards, measured.controls]

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL: " + message)
