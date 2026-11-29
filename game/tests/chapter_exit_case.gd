extends "res://tests/test_relay_online.gd"
## Exercise real scene exit, retained session and durable coordinator requests.
## Only HTTP and storage are the same controlled doubles as the online suite.
## The case body shared by test_chapter_exit_1/_2/_3 (each runs a third of the
## chapters) and test_friend_presence_ui; this file is not a CI suite itself.
const Registry = preload("res://services/chapter_registry.gd")
const StopRequest = preload("res://services/stop_request.gd")
const LogWatch = preload("res://tests/log_watch.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
## Errors leaving a chapter must never log: a store wired twice when Main is
## built again, a missing file read as damaged JSON, and the room camera read
## after it left the tree.
const WATCHED := ["already connected", "Parse JSON failed", "is_inside_tree()"]

func _run() -> void:
	await _run_chapters(Registry.keys())

## test_chapter_exit_1/_2/_3 each take a third of the chapters by index (see
## _part_keys), so every suite finishes well inside CI's 120 s limit.
func _part_keys(part: int) -> Array:
	var all: Array[String] = Registry.keys()
	var picked: Array = []
	for index: int in all.size():
		if index % 3 == part: picked.append(all[index])
	return picked

func _run_chapters(keys: Array) -> void:
	var watch: LogWatch = LogWatch.start(WATCHED)
	for key: String in keys:
		_load_chapter(key)
		await _leave_during_read(key)
		await _leave_during_submission(key, false)
		await _leave_during_submission(key, true)
	for phrase: String in WATCHED:
		_check(watch.count(phrase) == 0, "Leaving chapters logs no '%s' error (%d)" % [phrase, watch.count(phrase)])
	watch.stop()
	for path: String in cleanup_paths:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
	await create_timer(0.2).timeout
	print("After You chapter exit: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _load_chapter(key: String) -> void:
	level = Registry.definition(key)
	var names := ["relay-a", "relay-b", "garden-a", "garden-b", "initial-checkpoint", "relay-checkpoint", "final-checkpoint"]
	var files := names if key == Registry.RELAY else ["a-little-lift-a", "a-little-lift-b", "a-place-to-grow-a", "a-place-to-grow-b", "initial-checkpoint", "lift-checkpoint", "final-checkpoint"]
	var folder := "v2" if key == Registry.RELAY else "first_steps"
	if Registry.is_lighthouse(key):
		# Its first two stages from the six-stage chain, in the same named slots.
		var chain: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/lighthouse/v2-chain.json"))
		var picked := [chain.pairs[0].a, chain.pairs[0].b, chain.pairs[1].a, chain.pairs[1].b, chain.initial, chain.checkpoints[1], chain.checkpoints[2]]
		for index: int in names.size(): fixtures[names[index]] = picked[index]
		return
	if Registry.is_cooperative(key):
		folder = "journey" if Registry.is_journey(key) else "cooperative"
		# A later version of a chapter keeps its fixtures under its own versioned name.
		var name: String = level.id if int(level.version) == 1 else "%s-v%d" % [level.id, int(level.version)]
		var stage := "" if int(level.version) == 1 else name + "-"
		# On open turns a stage's closing turn is its last turn file (-b, -c, ...).
		files = [stage + level.stages[0].id + "-a", _closing(folder, stage + level.stages[0].id), stage + level.stages[1].id + "-a", _closing(folder, stage + level.stages[1].id), name + "-initial-checkpoint", stage + level.stages[0].id + "-checkpoint", name + "-final-checkpoint"]
	for index: int in names.size():
		fixtures[names[index]] = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/" + folder + "/" + files[index] + ".json"))

## A stage's closing turn fixture: its last turn by letter (open_turns.gd LETTERS).
static func _closing(folder: String, prefix: String) -> String:
	var last := prefix + "-b"
	for letter: String in "cdefghijklmnopqrst":
		if not FileAccess.file_exists("res://tests/fixtures/%s/%s-%s.json" % [folder, prefix, letter]): break
		last = prefix + "-" + letter
	return last

func _snapshot(api: FakeApi, owner: String) -> Dictionary:
	var value := super._snapshot(api, owner)
	value.level_id = level.id
	value.level_version = level.version
	if Registry.is_cooperative(Registry.resolve(value)):
		# This room contains retained native fixtures, not a freshly created room
		# using the registry's preferred rules. Keep its original recording pin.
		value["simulation_version"] = int(fixtures["relay-a"].simulation_version)
	# Open turns (core/physical/open_turns.gd): the room says how far its stage has gone, no passes yet.
	# Fingerprints (services/open_turn_store.gd): turn 1 comes as its fingerprint, and in full as the newest.
	if OpenTurns.rules(int(value.get("simulation_version", level.get("simulation_version", 0)))):
		var stage_index := int(value.stage_index)
		var done: bool = stage_index >= level.stages.size()
		var first: Variant = value.recording_a
		value["open_turns"] = {"turn": 0 if done else (1 if first == null else 2), "cap": 0 if done else OpenTurns.cap(level.stages[stage_index]), "must_finish": false, "pass_bytes": 0,
			"turn_hashes": [first.recording_hash] if first is Dictionary else [], "newest": first, "closing": null}
		if first is Dictionary: value.recording_a = OpenTurnStore.strip(first)
	return value

func _open_case(key: String) -> Dictionary:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var app := Main.new()
	var path := "user://chapter-exit-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	cleanup_paths.append(path)
	app.saves = Save.new(path)
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.api.queue_free()
	var api := _api()
	root.remove_child(api)
	app.add_child(api)
	app.api = api
	app.identity_read_state = Main.IdentityReadState.LOADED
	app.identity_data = {"player_id": HOST, "device_token": api.device_token}
	app.saves.data.settings.sound = false
	app.saves.data.settings.haptics = false
	app.saves.data.settings.reduced_motion = true
	app.saves.data.settings.assistance = true
	app.room_hub_flow.selected_chapter = key
	var store := MemoryStore.new()
	var session := Session.new(api, app._relay_identity, store)
	app.relay_session = session
	api.exists = true
	api.joined = true
	api.revision = 1
	_check(await session.open_room(ROOM), "Authenticated room read accepts the native chapter fixtures: " + key)
	_check(session.coordinator.snapshot().get("simulation_version", level.simulation_version) == fixtures["relay-a"].simulation_version, "Retained room keeps the exact native fixture rule version: " + key)
	session.capabilities = {"mutations_enabled": true}
	# A keepsake check Home's worker is running (its stop request) while the room opens.
	var check_stop := StopRequest.new()
	app.home_keepsakes._worker_stop = check_stop
	await RoomEntry.enter(self, app)
	_check(check_stop.stopped(), "Opening the room asks Home's running keepsake check to stop after its stage: " + key)
	app.home_keepsakes._worker_stop = null
	var preview: Node = app.relay_child
	preview.set_process(false)
	preview.set_physics_process(false)
	await process_frame
	_check(preview.chapter_key == key and preview.mode == "ready", "Real parent opens the requested chapter: " + key)
	return {"viewport": viewport, "app": app, "api": api, "session": session, "store": store, "preview": preview}

func _leave_during_read(key: String) -> void:
	var scene := await _open_case(key)
	var preview: Node = scene.preview
	var session: RefCounted = scene.session
	var api: FakeApi = scene.api
	var before := Canonical.digest(scene.store.values)
	var calls := api.calls.size()
	api.hold_next = true
	preview.online_refresh_queued = true
	preview._service_online_refresh()
	_check(api.busy and session.busy() and api.calls.size() == calls + 1 and api.calls.back().method == HTTPClient.METHOD_GET, "Automatic refresh is truly awaiting a single GET before Back: " + key)
	var button: Button = _button_named(preview, "Back")
	_check(button != null and not button.disabled, "The actual Back button is available during refresh: " + key)
	if button != null: button.pressed.emit()
	_check(scene.app.relay_child == null and scene.app.mode == "rooms" and is_instance_valid(scene.app.room_hub_flow.screen), "One Back tap immediately returns to the room hub while GET is pending: " + key)
	_check(session.busy() and scene.app.relay_session == session and Canonical.digest(scene.store.values) == before, "Back retains the API owner and leaves saved room bytes unchanged: " + key)
	# Let the old implementation finish too, so the negative run has no leaked
	# request or scene after its failed immediate-exit assertion.
	if scene.app.relay_child != null: scene.app._leave_online_relay()
	var retired: WeakRef = weakref(preview)
	await process_frame
	api.release.emit()
	await process_frame
	_check(retired.get_ref() == null and scene.app.relay_child == null and scene.app.mode == "rooms", "Late refresh cannot restore the departed chapter or overlay: " + key)
	_check(not session.busy() and _room_calls(api) == calls + 1 and Canonical.digest(scene.store.values) == before, "The retained GET drains with no POST or unnecessary save: " + key)
	scene.viewport.queue_free()
	await process_frame

## Requests other than the hub's own inbox read, which opening the hub makes.
## The room's own calls: not the hub's reads (its inbox, and its one
## capabilities read per identity for Leave room and the Hard chip).
func _room_calls(api: FakeApi) -> int:
	return api.calls.filter(func(call: Dictionary) -> bool: return call.path not in ["/v1/room-inbox", "/v2/capabilities"]).size()

func _leave_during_submission(key: String, lose_reply: bool) -> void:
	var scene := await _open_case(key)
	var preview: Node = scene.preview
	var session: RefCounted = scene.session
	var api: FakeApi = scene.api
	preview._begin()
	for input: Dictionary in Registry.simulation_script(key).expand_recording_inputs(fixtures["relay-a"]):
		preview.advance_input(input)
	preview._finish()
	_check(preview.mode == "review" and not session.coordinator.draft().is_empty(), "Actual controls produce a saved, uncommitted review: " + key)
	var solo_before := Canonical.digest(scene.app.saves.data)
	api.hold_next = true
	api.drop_next = lose_reply
	preview._accept()
	var pending: Dictionary = session.coordinator.pending()
	var before := Canonical.digest(scene.store.values)
	_check(api.busy and not pending.is_empty() and api.calls.back().method == HTTPClient.METHOD_POST, "Submission is durably journaled before the held POST: " + key)
	var reopened := Session.Coordinator.new(session.transport, scene.store.load_scope, scene.store.save_scope, scene.app._relay_identity)
	_check(reopened.bind_room(ROOM) and Canonical.same(reopened.pending(), pending), "A fresh coordinator can recover the exact request before any reply: " + key)
	preview._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(scene.app.relay_child == null and scene.app.mode == "rooms", "Android Back leaves for the room hub while the saved contribution awaits acknowledgement: " + key)
	_check(Canonical.digest(scene.store.values) == before and Canonical.same(session.coordinator.pending(), pending), "Leaving does not erase or rewrite the pending contribution: " + key)
	if scene.app.relay_child != null: scene.app._leave_online_relay()
	var retired: WeakRef = weakref(preview)
	await process_frame
	api.release.emit()
	await process_frame
	_check(retired.get_ref() == null and scene.app.mode == "rooms" and scene.app.relay_child == null and not session.busy(), "Late submission response cannot reopen its review or photo card: " + key)
	_check(api.receipts.size() == 1 and _post_count(api) == 1, "The original contribution was submitted exactly once: " + key)
	if lose_reply:
		_check(Canonical.same(session.coordinator.pending().get("body", {}), pending.body), "A lost acknowledgement retains the identical request and idempotency key: " + key)
		_check(await session.coordinator.reconcile() and session.coordinator.pending().is_empty(), "Explicit receipt checking recovers the acknowledgement after exit: " + key)
	else:
		_check(session.coordinator.pending().is_empty() and session.coordinator.last_receipt().recording_hash == fixtures["relay-a"].recording_hash, "A validated acknowledgement persists after the presentation is gone: " + key)
	_check(_post_count(api) == 1 and Canonical.digest(scene.app.saves.data) == solo_before, "Receipt recovery never resubmits or changes the solo journey: " + key)
	await RoomEntry.enter(self, scene.app)
	_check(scene.app.relay_child != null and scene.app.relay_child.mode == "online_waiting", "Reopening shows the confirmed next-player state: " + key)
	scene.app._leave_online_relay()
	scene.viewport.queue_free()
	await process_frame

func _post_count(api: FakeApi) -> int:
	var count := 0
	for request: Dictionary in api.calls:
		if request.method == HTTPClient.METHOD_POST: count += 1
	return count
