extends "res://tests/test_replay_loading_feedback.gd"
## The Replays page as a player uses it, solo and Together, on the real Main:
## many attempts of one level, a run removed, a tap while the list is still
## checked, coming back from a replay, and rooms that arrive, empty or fail.
const LeaveRoute = preload("res://services/leave_route.gd")
const ReplayRun = preload("res://services/replay_run.gd")
const ScreenSwitch = preload("res://services/screen_switch.gd")
const SoloReplayLaunch = preload("res://services/solo_replay_launch.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const KnownCheckpoints = preload("res://core/physical/known_checkpoints.gd")
const THIRD := "TTTTTTTTTTTTTTTTTTTTTT"
## Wide, as every phone, and short enough that a few rows scroll.
const LIST_SIZE := Vector2i(1280, 560)

## Main with the chapter opens noted instead of changing the scene.
class Phone extends "res://main.gd":
	var opened: Array = []
	var said: Array = []
	func _open_chapter_preview(_scene: String, replay_context: Dictionary = {}, hard: Dictionary = {}) -> void:
		opened.append({"context": replay_context, "hard": hard})
	func _open_premium_chapter(scene: String, replay_context: Dictionary = {}, hard: Dictionary = {}) -> void:
		_open_chapter_preview(scene, replay_context, hard)
	func _toast(text: String) -> void:
		said.append(text)
	## Set before it enters the tree: _ready then reads the account from it.
	var keychain: Node
	func _setup_turn_notifications() -> void:
		if keychain != null:
			secrets.free()
			secrets = keychain
			add_child(secrets)
			secrets.completed.connect(_secret_completed)
		super()

## A secure store that answers only once released, so the account is still being read.
class Keychain extends Node:
	signal completed(id: String, operation: String, payload: Dictionary)
	signal failed(id: String, operation: String, code: String)
	var values: Dictionary = {}
	var held: Array = []
	var released := false
	func is_available() -> bool: return true
	func get_secret(name: String) -> String:
		var id := "read-" + name
		held.append([id, {"found": values.has(name), "value": values.get(name)}])
		if released: release.call_deferred()
		return id
	func release() -> void:
		released = true
		while not held.is_empty():
			var answer: Array = held.pop_front()
			completed.emit(answer[0], "get", answer[1])

## Every saved attempt passes, so attempts can differ without a recording for each.
class Passing extends Journey:
	func _validate_state(_value: Variant, _trusted: Dictionary = {}) -> Dictionary: return {"valid": true}
class PassingSolo extends "res://services/solo_replay_collection.gd":
	func _validator(job: Dictionary) -> RefCounted: return Passing.new(str(job.path), null, str(job.chapter))

## Answers by path; anything else is offline.
class RoomsApi extends FakeApi:
	signal release
	var replies: Dictionary = {}
	var hold := ""
	func request_json(method: int, path: String, body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		calls.append({"method": method, "path": path, "body": body.duplicate(true)})
		if path == hold: await release
		return replies.get(path, {"ok": false, "status": 0, "code": "connection_interrupted"}).duplicate(true)

var viewport: SubViewport
var modified: Dictionary = {}

func _run() -> void:
	directory = "user://home-replays-" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(directory)
	viewport = SubViewport.new()
	viewport.size = LIST_SIZE
	viewport.handle_input_locally = true
	root.add_child(viewport)
	var app := _phone()
	await process_frame
	await _attempts(app)
	await _removed_run(app)
	await _row_play(app)
	await _tap_while_checking(app)
	await _back_from_replay(app)
	_hand_off()
	await _inside_a_replay()
	await _together_rooms(app)
	await _together_parts(app)
	await _together_refresh(app)
	await _together_errors(app)
	await _back_from_hard_run(app)
	viewport.queue_free()
	await process_frame
	print("HOME REPLAYS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _phone(keychain: Node = null) -> Node:
	var app := Phone.new()
	app.keychain = keychain
	app.saves = Storage.new(directory + "/save.json")
	app.saves.data.settings.haptics = false
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.world.set_process(false)
	app.api.queue_free()
	api = RoomsApi.new()
	app.add_child(api)
	app.api = api
	app.application_backgrounded = false
	return app

func _open_solo(app: Node, solo: RefCounted, name: String) -> void:
	solo.set("modified_time", func(path: String) -> int: return int(modified.get(path, 0)))
	app._show_home()
	app.replays_flow.solo_replays = solo
	app.replays_flow.solo_replay_index = Index.new("%s/%s-index.json" % [directory, name])
	app.replays_flow.solo_replay_visibility = Visibility.new("%s/%s-visibility.json" % [directory, name])
	app.replays_flow._solo_collection_started = false
	app.replays_flow._selected_solo_attempt = {}
	app.replays_flow.show_collection()

func _state(chapter: String, pairs: Array) -> Dictionary:
	var level := Registry.definition(chapter)
	return {"schema_version": level.schema_version, "simulation_version": level.simulation_version, "level_id": level.id, "level_version": level.version, "definition_hash": Canonical.digest(level), "pairs": pairs, "a": {}, "draft": {}}

func _pairs(chapter: String) -> Array:
	var pairs: Array = []
	for recorded: Dictionary in ChapterChain.read(chapter).pairs:
		var pair := {"a": recorded.a, "b": recorded.b}
		if recorded.turns.size() > 2: pair["passes"] = recorded.turns.slice(1, recorded.turns.size() - 1)
		pairs.append(pair)
	return pairs

func _paths(name: String) -> Dictionary:
	var paths := {}
	for chapter: String in Registry.keys(): paths[chapter] = "%s/%s-%s.json" % [directory, name, chapter.validate_filename()]
	return paths

## Another play of the same part.
func _other(pair: Dictionary, mark: int) -> Dictionary:
	var next := pair.duplicate(true)
	next.b["recording_hash"] = str(mark).repeat(64).left(64)
	return next

func _archive(path: String, state: Dictionary, at: int) -> void:
	_check(Archive.save(path, "relay", state, Journey.MAX_SAVE_BYTES, Journey.MAX_ARCHIVED_ATTEMPTS).is_empty(), "An earlier attempt is kept")
	modified["%s.attempt-%s.json" % [path, Canonical.digest(state)]] = at

func _journal(path: String, state: Dictionary, at: int) -> void:
	var envelope := Storage.defaults()
	envelope.generation = 1
	envelope["relay"] = state
	_write(path, envelope)
	modified[path] = at

## Trying a later stage again keeps the attempt it replaces, so several attempts share their first parts.
var _attempt_paths: Dictionary = {}
func _attempts(app: Node) -> void:
	var paths := _paths("attempts")
	_attempt_paths = paths
	var long: String = Registry.keys().filter(func(key: String) -> bool: return Registry.definition(key).stages.size() >= 4)[0]
	var played := _pairs(long)
	var first := _pairs(Registry.FIRST_STEPS)
	var path := str(paths[long])
	# Played in this order: the last stage three times over, then the level started again.
	for take in range(3): _archive(path, _state(long, played.slice(0, played.size() - 1) + [_other(played[-1], take + 1)]), 1000 + take)
	# Put aside by a retry from stage 2, then played no further: the longer attempts hold these same parts.
	_archive(path, _state(long, played.slice(0, 2)), 1500)
	_journal(path, _state(long, [_other(played[0], 7), _other(played[1], 8)]), 3000)
	_journal(str(paths[Registry.FIRST_STEPS]), _state(Registry.FIRST_STEPS, first), 2000)
	_open_solo(app, PassingSolo.new(paths, ""), "attempts")
	await _finish_scan(app)
	var entries: Array = app.replays_flow._solo_collection_entries()
	_check(entries.size() == 5, "Every attempt has its own row and none is listed twice (%d)" % entries.size())
	_check(entries.all(func(entry: Dictionary) -> bool: return entry.stages.size() <= Registry.definition(str(entry.chapter_key)).stages.size()), "No row holds more parts than its level")
	var titles: Array = entries.map(func(entry: Dictionary) -> String: return "%s %d" % [str(entry.chapter_key).get_slice("@", 0), int(entry.attempt)])
	var name := long.get_slice("@", 0)
	_check(titles == [name + " 4", "first-steps 1", name + " 3", name + " 2", name + " 1"], "The newest attempt comes first, and attempts are numbered in the order they were played: " + str(titles))
	app.opened.clear()
	app.said.clear()
	var tried := 0
	for entry: Dictionary in entries:
		for part in range(entry.rows.size()):
			tried += 1
			await app.replays_flow._play_solo_entry(entry, part)
	_check(app.opened.size() == tried and app.said.is_empty(), "Every part of every attempt plays (%d of %d)" % [app.opened.size(), tried])

func _labels(node: Node) -> Array:
	return node.find_children("*", "Label", true, false).filter(func(label: Label) -> bool: return label.is_visible_in_tree()).map(func(label: Label) -> String: return label.text)

## Every run's card has the same places; its trash takes the whole run, and the list stays where it was.
func _removed_run(app: Node) -> void:
	var flow: Node = app.replays_flow
	await _frames(3)
	var entries: Array = flow._solo_collection_entries()
	var places := {}
	for entry: Dictionary in entries:
		flow._selected_solo_attempt = entry.duplicate()
		flow._selected_solo_attempt["part"] = 0
		flow.show_collection()
		await _frames(3)
		places[_button(app.overlay, "Watch replay").get_global_rect()] = true
		var strip: ScrollContainer = _strip(app)
		var cut: Array = strip.stages().filter(func(stage: int) -> bool:
			var tile: Rect2 = strip.tile(stage).get_global_rect()
			var shown: Rect2 = strip.get_global_rect()
			return tile.intersects(shown.grow(-1)) and not shown.grow(1).encloses(Rect2(tile.position.x, shown.position.y, tile.size.x, shown.size.y)))
		_check(cut.is_empty(), "No stage is cut at a side (%s)" % str(cut))
	_check(places.size() == 1, "Watch replay is in the same place for every run: " + str(places.keys()))
	var last: Dictionary = entries[-1]
	flow._selected_solo_attempt = last.duplicate()
	flow._selected_solo_attempt["part"] = 0
	flow.show_collection()
	await _frames(3)
	var scroll: ScrollContainer = app._bounded_card_scroll
	scroll.scroll_vertical = 100000
	await _frames(2)
	var kept := scroll.scroll_vertical
	_check(kept > 0, "The list is long enough to scroll")
	flow._confirm_remove_solo_run(last)
	_check(_has_text(app.overlay, str(last.rows[0].chapter_title) + " · " + ReplayRun.when(last)), "The confirm names the level and date")
	_button(app.overlay, "Cancel").pressed.emit()
	# A redraw or a Play before the list has its height still reads the place it is going to.
	flow.show_collection()
	_check(flow._drawn_scroll() == kept, "A second redraw keeps the place (%d of %d)" % [flow._drawn_scroll(), kept])
	await _frames(3)
	_check(app._bounded_card_scroll.scroll_vertical == kept, "Cancel comes back to the same place in the list (%d of %d)" % [app._bounded_card_scroll.scroll_vertical, kept])
	app.said.clear()
	flow._confirm_remove_solo_run(last)
	_button(app.overlay, "Remove").pressed.emit()
	await _frames(3)
	var left: Array = flow._solo_collection_entries()
	_check(left.size() == entries.size() - 1 and not left.any(func(entry: Dictionary) -> bool: return entry.key == last.key), "The whole run goes, and only it (%d of %d)" % [left.size(), entries.size()])
	_check(app.said == ["Replay removed"], "The toast says so: " + str(app.said))
	_check(app._bounded_card_scroll.scroll_vertical > 0, "Removing a run keeps the place in the list")

## A row's Play plays the whole attempt, passing over a part that was removed, and leaves the picked part as it was.
func _row_play(app: Node) -> void:
	var flow: Node = app.replays_flow
	_open_solo(app, PassingSolo.new(_attempt_paths, ""), "row-play")
	await _finish_scan(app)
	await _frames(3)
	var entries: Array = flow._solo_collection_entries()
	var at := 0
	for index in range(entries.size()):
		if entries[index].rows.size() > entries[at].rows.size(): at = index
	var entry: Dictionary = entries[at]
	var count: int = entry.rows.size()
	_check(flow.solo_replay_visibility.hide(entry.rows[1]), "A middle part is removed")
	flow.show_collection()
	await _frames(3)
	entry = flow._solo_collection_entries()[at]
	flow._selected_solo_attempt = entry.duplicate()
	flow._selected_solo_attempt["part"] = 1
	app.opened.clear()
	_buttons(app.overlay).filter(func(button: Button) -> bool: return button.text == "Play")[at].pressed.emit()
	await _frames(6)
	_check(app.opened.size() == 1, "The row's Play opens the replay")
	if app.opened.size() == 1:
		var context: Dictionary = app.opened[0].context
		_check(int(context.start_stage_index) == 0 and int(context.selected_stage_index) == count - 1, "It plays from the first part to the last: %s to %s" % [context.start_stage_index, context.selected_stage_index])
		_check(context.skipped_stage_indexes == [1], "The removed part is passed over: " + str(context.skipped_stage_indexes))
	_check(int(flow._selected_solo_attempt.part) == 1, "The part picked on the page stays picked")

## In the replay itself: the removed part is passed over, and its pause card has a way back to Replays.
func _inside_a_replay() -> void:
	var key: String = Registry.keys().filter(func(chapter: String) -> bool: return Registry.definition(chapter).stages.size() >= 4)[0]
	var context := {"schema_version": 1, "chapter_key": key, "selected_stage_index": 2, "start_stage_index": 0,
		"skipped_stage_indexes": [1], "accepted_pairs": _pairs(key).slice(0, 3), "visibility_key": "x"}
	_check(SoloReplayLaunch.write(context), "A replay is handed to its chapter")
	var scene: Node = load(Registry.solo_scene(key)).instantiate()
	scene.chapter_key = key
	viewport.add_child(scene)
	scene.set_process(false)
	scene.set_physics_process(false)
	await _frames(3)
	_check(scene.mode == "replay" and scene.replay_pair_index == 0, "The replay starts at its first part: %s %d" % [scene.mode, scene.replay_pair_index])
	scene._replay_ended()
	_check(scene.replay_pair_index == 2, "The removed part is not played: part %d follows" % (scene.replay_pair_index + 1))
	scene._pause()
	var back := scene.overlay.find_child("CardBack", true, false) as Button
	_check(back != null and back.accessibility_name == PlayerCopy.CARD_BACK_REPLAYS and scene.overlay.find_child("CardHome", true, false) != null, "The pause card offers Replays as well as Home")
	viewport.remove_child(scene)
	scene.queue_free()
	await process_frame

## Back from a Hard run watched on Together: the same tab, room and part.
func _back_from_hard_run(app: Node) -> void:
	_seed_rooms(app)
	_open_together(app)
	await _finish_load(app)
	var flow: Node = app.replays_flow
	var room := "chapter:" + OTHER
	flow.show_shared_replay_room(room)
	flow._shared_preview_id = "p0-1"
	flow._draw_shared_replay_memories(app.shared_replays.listed(room))
	app.opened.clear()
	await flow.launch_hard_run({"chapter_key": Registry.RELAY, "id": "synthetic"}, 0)
	_check(app.opened.size() == 1 and app.opened[0].hard.get("kind") == "watch", "A Hard run opens to watch")
	# The viewer is another scene: Back builds a new Home, which has yet to read the account.
	app.queue_free()
	await process_frame
	var keychain := Keychain.new()
	keychain.values["player_identity"] = JSON.stringify({"player_id": HOST, "device_token": "synthetic-token"})
	ScreenSwitch._arrival = LeaveRoute.REPLAYS
	app = _phone(keychain)
	flow = app.replays_flow
	app.shared_replays = Shared.new(api, app._relay_identity, _cache, _online)
	_check(app.identity_loading and app.mode == "shared_replays" and is_instance_valid(flow._shared_replay_loading_bar) and not _has_text(app.overlay, PlayerCopy.MAIN_1E12325B0B49), "Back from it on a new Home: Together waits for the account (%s)" % app.mode)
	keychain.release()
	var guard := 0
	while app.identity_loading and guard < 100:
		guard += 1
		await process_frame
	flow.service_shared_replays()
	await _finish_load(app)
	_check(app.mode == "shared_memories" and flow.shared_replay_room == room and flow._shared_preview_id == "p0-1", "Back from it: Together, the same room and part (%s %s %s)" % [app.mode, flow.shared_replay_room, flow._shared_preview_id])

## A Play tap on a row still being checked is answered: it plays as soon as its check ends.
func _tap_while_checking(app: Node) -> void:
	var flow: Node = app.replays_flow
	var held := HeldSolo.new(_seed_solo(), "")
	Solo._verified.clear()
	var warm := Solo.new(held._paths, "")
	_open_solo(app, warm, "checking")
	await _finish_scan(app)
	Solo._verified.clear()
	app._show_home()
	flow.solo_replays = held
	flow._solo_collection_started = false
	flow.show_collection()
	var row: int = flow._solo_collection_entries().map(func(entry: Dictionary) -> String: return entry.chapter_key).find(Registry.RELAY)
	_check(row >= 0 and flow._solo_collection_entries()[row].checking, "A row of the last list is still being checked")
	app.opened.clear()
	app.said.clear()
	var play: Button = _buttons(app.overlay).filter(func(button: Button) -> bool: return button.text == "Play")[row]
	_check(not play.disabled, "Play on a row being checked can be tapped")
	play.pressed.emit()
	await _frames(4)
	_check(app.opened.is_empty() and app.overlay.find_child("ReplayLaunchWait", true, false) != null, "The tap shows a wait while the row is checked")
	for _source in range(8): held.gate.post()
	var guard := 0
	while app.opened.is_empty() and app.said.is_empty() and guard < 2000:
		flow.service_solo_collection()
		guard += 1
		await process_frame
	_check(app.opened.size() == 1 and app.said.is_empty() and app.opened[0].context.get("chapter_key") == Registry.RELAY, "The replay tapped opens once its check ends")
	await _finish_scan(app)

## A solo replay comes back to Replays, on the same row, part and place in the list.
func _back_from_replay(app: Node) -> void:
	_check(LeaveRoute.target(false, false, true) == "replays", "Back from a solo replay goes to Replays")
	var flow: Node = app.replays_flow
	_open_solo(app, PassingSolo.new(_attempt_paths, ""), "attempts")
	await _finish_scan(app)
	await _frames(3)
	var entries: Array = flow._solo_collection_entries()
	flow._selected_solo_attempt = entries[-1].duplicate()
	flow._selected_solo_attempt["part"] = 1
	flow.show_collection()
	await _frames(3)
	app._bounded_card_scroll.scroll_vertical = 100000
	await _frames(2)
	var kept: int = app._bounded_card_scroll.scroll_vertical
	_button(app.overlay, "Watch replay").pressed.emit()
	await _frames(6)
	viewport.remove_child(app)
	var next := Phone.new()
	next.saves = Storage.new(directory + "/save.json")
	next.replays_flow.solo_replays = PassingSolo.new(_attempt_paths, "")
	next.replays_flow.solo_replays.set("modified_time", func(path: String) -> int: return int(modified.get(path, 0)))
	next.replays_flow.solo_replay_index = Index.new(directory + "/attempts-index.json")
	next.replays_flow.solo_replay_visibility = Visibility.new(directory + "/attempts-visibility.json")
	ScreenSwitch._arrival = "replays"
	viewport.add_child(next)
	next.set_process(false)
	next.set_physics_process(false)
	_check(next.mode == "collection", "Home opens on Replays")
	if next.mode == "collection":
		await _frames(3)
		_check(str(next.replays_flow._selected_solo_attempt.get("key", "")) == str(entries[-1].key) and int(next.replays_flow._selected_solo_attempt.get("part", -1)) == 1, "The replay just watched is still selected")
		_check(next._bounded_card_scroll.scroll_vertical == kept, "The list is where it was left (%d of %d)" % [next._bounded_card_scroll.scroll_vertical, kept])
		await _finish_scan(next)
	next._show_home()
	next.replays_flow.show_collection()
	await _frames(3)
	_check(next._bounded_card_scroll.scroll_vertical == 0, "Opening Replays from Home starts at the top")
	viewport.remove_child(next)
	next.queue_free()
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.api = api

## Any attempt a journal can hold can be handed to its replay.
func _hand_off() -> void:
	var context := {"schema_version": 1, "chapter_key": Registry.RELAY, "selected_stage_index": 0, "accepted_pairs": ["x".repeat(3000000)], "visibility_key": "x"}
	_check(SoloReplayLaunch.write(context), "A long attempt (3 MB) is handed to its replay")
	SoloReplayLaunch.discard()

func _sign_in(app: Node) -> void:
	app.identity_loading = false
	app.identity_read_state = Main.IdentityReadState.LOADED
	app.identity_data = {"player_id": HOST, "device_token": "synthetic-token"}
	api.player_id = HOST
	api.device_token = "synthetic-token"

func _room(room_id: String, at: String) -> Dictionary:
	var room := _finished_room(room_id)
	room.updated_at = at
	return room

var _cache: Memory
var _online: OnlineMemory

## Three finished rooms on this phone, listed oldest first by the lobby; what Shared knows is on disk only.
func _seed_rooms(app: Node) -> void:
	_sign_in(app)
	_cache = Memory.new()
	_online = OnlineMemory.new()
	var times := {ROOM: "2026-09-14T12:00:00.000Z", OTHER: "2026-09-15T12:00:00.000Z", THIRD: "2026-09-16T12:00:00.000Z"}
	for room_id: String in times:
		var journal := Coordinator.new(_offline, _online.load_scope, _online.save_game, app._relay_identity)
		_check(journal.bind_room(room_id) and journal._accept_snapshot(_room(room_id, times[room_id])), "A finished room is saved on this phone")
	_online.values["relay-lobby-v2:" + HOST] = {"schema_version": 1, "owner_player_id": HOST, "room_ids": [ROOM, OTHER, THIRD], "last_room": ROOM, "pending": {}}
	var seed := Shared.new(api, app._relay_identity, _cache, _online)
	_check(seed.load_saved() and seed.rooms().size() == 3, "Three shared rooms are saved on this phone")

func _open_together(app: Node) -> void:
	app._show_home()
	app.shared_replays = Shared.new(api, app._relay_identity, _cache, _online)
	app.replays_flow.shared_replay_room = ""
	app.replays_flow._shared_parts_checked.clear()
	app.replays_flow.show_shared_replays()

func _finish_load(app: Node) -> void:
	var guard := 0
	while app.shared_replays.local_loading() and guard < 4000:
		app.replays_flow.service_shared_replays()
		guard += 1
		await process_frame
	await _frames(2)

func _together_rooms(app: Node) -> void:
	_seed_rooms(app)
	_open_together(app)
	# Its first room opens while the others are still checked.
	var guard := 0
	while app.mode != "shared_memories" and guard < 4000:
		app.replays_flow.service_shared_replays()
		guard += 1
		await process_frame
	_check(app.replays_flow.shared_replay_room == "chapter:" + THIRD, "Together opens on the newest room")
	await _finish_load(app)
	_check(app.replays_flow.shared_replay_room == "chapter:" + THIRD and app.replays_flow._listed_shared_rooms().size() == 3, "The page stays on that room when every room is checked")
	# Every stage of a room deleted: its card stays the picked one, beside the others.
	for id: String in ["p0-0", "p0-1"]:
		var key := "chapter:" + THIRD
		for entry: Dictionary in app.shared_replays.local_entries(key):
			if entry.pair.pair_id == id: _check(app.shared_replays.remove_memory(key, id, entry), "A part is deleted")
	app.replays_flow._draw_shared_replay_memories(app.shared_replays.listed("chapter:" + THIRD), "Replay deleted")
	await _frames(2)
	var cards: Array = _rows(app)
	_check(cards.size() == 3 and _strip(app) == null and _button(app.overlay, "Watch replay") == null, "An emptied room keeps its card and has nothing to watch (%d cards)" % cards.size())

## Parts the friend's phone has and this one lacks stay listed after a look elsewhere, in stage order.
func _together_parts(app: Node) -> void:
	_seed_rooms(app)
	var key := "chapter:" + THIRD
	var full: Dictionary = _cache.values["shared-replays:%s:%s" % [HOST, key]]
	var first: Dictionary = full.entries["p0-0"]
	full.entries.erase("p0-0")
	_online.values.erase("relay-room-v2:%s:%s" % [HOST, THIRD])
	_online.values["relay-lobby-v2:" + HOST].room_ids = [ROOM, OTHER]
	api.replies["/v2/rooms/%s/collection" % THIRD] = {"ok": true, "status": 200, "data": {"pairs": [{"pair_id": "p0-0", "branch": 0, "stage_index": 0, "a_hash": first.pair.a.recording_hash, "b_hash": first.pair.b.recording_hash, "checkpoint_hash": first.pair.checkpoint.checkpoint_hash}]}}
	_open_together(app)
	await _finish_load(app)
	_check(app.replays_flow.shared_replay_room == key, "The room with a part missing is open")
	await _frames(6)
	_check(_missing_stage(app), "The missing stage has its faded picture in its place")
	# Offline from here on: only what the phone knows can show it.
	api.replies.clear()
	app.replays_flow.show_collection()
	app.replays_flow.show_shared_replays()
	_check(_missing_stage(app), "The missing stage is still there on the first frame after a look at Solo")
	await _finish_load(app)
	_check(_missing_stage(app), "The missing stage is still there once the rooms are checked again")
	# Back from the viewer: the same place in the list.
	viewport.size = Vector2i(1280, 480)
	await _frames(4)
	app.replays_flow.show_shared_replay_room(key)
	await _frames(4)
	app._bounded_card_scroll.scroll_vertical = 100000
	await _frames(2)
	var kept: int = app._bounded_card_scroll.scroll_vertical
	_check(kept > 0, "The list of runs is long enough to scroll")
	app.replays_flow._play_shared_entries(app.shared_replays.local_entries(key))
	_check(app.mode == "shared_replay", "The replay plays")
	app.replays_flow._leave_shared_replay()
	await _frames(4)
	_check(app._bounded_card_scroll.scroll_vertical == kept, "Back from a replay is the same place in the list (%d of %d)" % [app._bounded_card_scroll.scroll_vertical, kept])
	viewport.size = LIST_SIZE
	await _frames(4)
	# Watched from its second stage: the first comes along to jump back to, when this phone has it.
	_check(await _watched_from(app, "chapter:" + ROOM, 1) == [[0, 1], 1], "The whole run opens, playing from the stage picked")
	_check(await _watched_from(app, key, 1) == [[1], 0], "A run whose first stage is missing opens with the one it has")
	app.replays_flow.show_shared_replay_room(key)
	await _frames(2)
	# A run with many redos keeps its newest part last.
	app.shared_replays._remote_rows[key] = ["p10-1", "p9-1"].map(func(id: String) -> Dictionary: return {"id": id, "stage_index": 1, "cached": false})
	_check(app.shared_replays.listed(key).map(func(row: Dictionary) -> String: return row.id) == ["p0-1", "p9-1", "p10-1"], "Parts are listed by redo then stage, by number")
	app.shared_replays._remote_rows.erase(key)

## The stages a room's run opens with when watched from `part`, and where it starts.
func _watched_from(app: Node, key: String, part: int) -> Array:
	app.replays_flow.show_shared_replay_room(key)
	await _frames(2)
	app.replays_flow._play_shared_run(key, app.replays_flow._together_runs(app.replays_flow._listed_shared_rooms(true), app.shared_replays.listed(key))[key][0], part)
	var view: Node = app.shared_replay_child
	if view == null: return []
	var opened := [view.sequence.map(func(saved: Dictionary) -> int: return int(saved.pair.stage_index)), view.start_part]
	app.replays_flow._leave_shared_replay()
	await _frames(2)
	return opened

## Both stages are pictured, the first one faded as this phone does not have it.
func _missing_stage(app: Node) -> bool:
	var strip := _strip(app)
	return strip != null and strip.stages() == [0, 1] and strip.tile(0).get_node("Column").modulate.a < 1.0 and strip.tile(1).get_node("Column").modulate.a == 1.0

## Refresh: a finished room whose replay left the server, and one on a retired
## level version, are no error; a finished room this phone lacks is offered.
func _together_refresh(app: Node) -> void:
	_seed_rooms(app)
	# THIRD was finished on another phone: nothing of it is here.
	_online.values["relay-lobby-v2:" + HOST].room_ids = [ROOM, OTHER]
	_online.values.erase("relay-room-v2:%s:%s" % [HOST, THIRD])
	for scope: String in ["shared-replays:%s:chapter:%s" % [HOST, THIRD]]: _cache.values.erase(scope)
	_cache.values["shared-replays:%s:index" % HOST].rooms.erase("chapter:" + THIRD)
	_open_together(app)
	await _finish_load(app)
	var moved := _room(ROOM, "2026-09-14T12:00:00.000Z")
	var checkpoint_hash: String = moved.checkpoint.checkpoint_hash
	for field: String in ["checkpoint", "invite_code", "invite_expires_at", "open_turns", "validation"]: moved.erase(field)
	moved.merge({"checkpoint_hash": checkpoint_hash, "replay_transfer_version": 1}, true)
	var retired := _room("UUUUUUUUUUUUUUUUUUUUUU", "2026-09-10T12:00:00.000Z")
	retired.level_id = "first-steps"
	retired.level_version = 1
	_check(Registry.retired_version(retired), "First Steps @1 is a retired version")
	api.replies["/v2/rooms"] = {"ok": true, "status": 200, "data": {"rooms": [moved, retired, _room(THIRD, "2026-09-16T12:00:00.000Z")]}}
	await app.replays_flow._refresh_shared_replay_rooms()
	await _frames(3)
	_check(app.shared_replays.last_error.is_empty(), "Refresh finds nothing wrong with rooms that finished normally: " + app.shared_replays.last_error)
	_check(app.replays_flow._listed_shared_rooms(true).any(func(room: Dictionary) -> bool: return room.room_id == THIRD), "A finished room this phone lacks is offered after a refresh")
	# The same room as the server sends it once its turns are fingerprints: nothing here proves it, so only its facts are known.
	_cache.values.erase("shared-replays:%s:chapter:%s" % [HOST, THIRD])
	_cache.values["shared-replays:%s:index" % HOST].rooms.erase("chapter:" + THIRD)
	KnownCheckpoints.clear()
	var bare := _room(THIRD, "2026-09-16T12:00:00.000Z")
	bare.checkpoint = KnownCheckpoints.flat(bare.checkpoint)
	# And one still in play there: no replay to list yet, and nothing wrong.
	var relay := ChapterChain.read(Registry.RELAY)
	var playing := _room("VVVVVVVVVVVVVVVVVVVVVV", "2026-09-17T12:00:00.000Z")
	playing.merge({"stage_index": 1, "active_role": "a", "completed_pair_ids": ["p0-0"], "checkpoint": KnownCheckpoints.flat(relay.checkpoints[1]), "level_id": relay.definition.id, "level_version": relay.definition.version, "definition_hash": Canonical.digest(relay.definition)}, true)
	api.replies["/v2/rooms"].data.rooms = [bare, playing]
	api.replies["/v2/rooms/%s/collection" % THIRD] = {"ok": true, "status": 200, "data": {"pairs": [{"pair_id": "p0-0", "branch": 0, "stage_index": 0, "a_hash": "a".repeat(64), "b_hash": "b".repeat(64), "checkpoint_hash": "c".repeat(64)}]}}
	_open_together(app)
	await _finish_load(app)
	await app.replays_flow._refresh_shared_replay_rooms()
	_check(app.shared_replays.last_error.is_empty() and app.shared_replays.elsewhere("chapter:" + THIRD), "A room played on another phone is found, with nothing wrong: " + app.shared_replays.last_error)
	_check(not app.shared_replays.rooms().any(func(room: Dictionary) -> bool: return room.room_id == playing.room_id), "A room still in play on another phone is not among the finished ones")
	_check(_rows(app).size() >= 2 and app.replays_flow.shared_replay_room != "chapter:" + THIRD, "A saved room stays open with the others' cards beside it")
	var keys: Array = app.replays_flow._listed_shared_rooms(true).map(func(room: Dictionary) -> String: return Shared._room_key(room))
	_rows(app)[keys.find("chapter:" + THIRD)].pressed.emit()
	await _frames(6)
	var known: Array = app.shared_replays.listed("chapter:" + THIRD)
	_check(app.replays_flow.shared_replay_room == "chapter:" + THIRD and known.size() == 1 and not known[0].get("cached", false) and _button(app.overlay, "Watch replay") != null, "Choosing it offers the stage the server knows, to download (%d)" % known.size())

## What went wrong with one room, or once, is not shown on every room from then on.
func _together_errors(app: Node) -> void:
	_seed_rooms(app)
	api.replies.clear()
	_cache.values["shared-replays:%s:chapter:%s" % [HOST, OTHER]].entries["p0-0"].pair.a.recording_hash = "0".repeat(64)
	_open_together(app)
	await _finish_load(app)
	_check(app.replays_flow.shared_replay_room == "chapter:" + THIRD, "A good room is open")
	_check(not _has_text(app.overlay, PlayerCopy.SHARED_REPLAY_COLLECTION_358437D8CCC9), "Another room's damaged replay is not reported on this one")
	# Offline when the room was first looked at: the friend's parts are asked for again later.
	var key := "chapter:" + THIRD
	_cache.values["shared-replays:%s:%s" % [HOST, key]].entries.erase("p0-0")
	_online.values.erase("relay-room-v2:%s:%s" % [HOST, THIRD])
	_online.values["relay-lobby-v2:" + HOST].room_ids = [ROOM]
	_open_together(app)
	await _finish_load(app)
	await _frames(4)
	var asked := func() -> int: return api.calls.filter(func(call: Dictionary) -> bool: return call.path == "/v2/rooms/%s/collection" % THIRD).size()
	var before: int = asked.call()
	app.replays_flow.show_collection()
	app.replays_flow.show_shared_replays()
	await _finish_load(app)
	await _frames(4)
	_check(before > 0 and asked.call() > before, "A check that failed offline is made again on the next visit")
