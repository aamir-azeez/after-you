extends SceneTree
## 0.9.1: level-next takes the place of the Sleeping Lighthouse, which is gone from the game. What a 0.9.0 player has of
## the old level ends calmly: its clears keep what came after it open, its keepsake, Hard marks and hat stay, and its runs,
## rooms, duels and replays are put aside with a line the game already had. Run as the game is, and while level-next is
## held back once more in a game of its own that has it (content/chapters/index.gd OFFER_ENV), with the unlock suite.
const Canonical = preload("res://core/v2/canonical.gd")
const Index = preload("res://content/chapters/index.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Unlocks = preload("res://services/chapter_unlocks.gd")
const Keepsakes = preload("res://services/home_keepsakes.gd")
const States = preload("res://services/home_keepsake_states.gd")
const KeepsakeCatalog = preload("res://services/home_keepsake_catalog.gd")
const HardMode = preload("res://services/hard_mode.gd")
const Journey = preload("res://services/relay_journey.gd")
const Inbox = preload("res://services/room_inbox_client.gd")
const Duels = preload("res://services/duels_client.gd")
const Collection = preload("res://services/shared_replay_collection.gd")
const RoomMarks = preload("res://services/retired_room_marks.gd")
const Session = preload("res://services/relay_online_session.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const Cosmetics = preload("res://services/cosmetic_catalog.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const OLD := "sleeping-lighthouse"
const OLD_KEY := "sleeping-lighthouse@3"
const OLD_HASH := "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
const NEW := "level-next"
const NEW_KEY := "level-next@1"
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const OLD_ROOM := "OOOOOOOOOOOOOOOOOOOOOO"
const NEW_ROOM := "NNNNNNNNNNNNNNNNNNNNNN"
const SCRATCH := "user://level-swap-%s.json"
var checks := 0
var failures := 0
var offered := false
var response: Dictionary = {}

class Store extends RefCounted:
	var values: Dictionary = {}
	func load_scope(scope: String) -> Dictionary: return {"ok": true, "found": values.has(scope), "value": values.get(scope, {}).duplicate(true)}
	func save_scope(scope: String, value: Dictionary) -> Dictionary:
		values[scope] = value.duplicate(true)
		return {"ok": true}
	func save_game(scope: String, value: Dictionary) -> Dictionary: return save_scope(scope, value)
	func remove_scope(scope: String) -> bool: return values.erase(scope)

class Api extends Node:
	var player_id := HOST
	var device_token := "synthetic-token"
	var base_url := "https://synthetic.invalid"
	var busy := false
	var rooms: Array = []
	func request_json(_method: int, path: String, _body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		if path == "/v2/capabilities":
			var chapter := Registry.descriptor(Registry.RELAY)
			return {"ok": true, "status": 200, "data": {"api_version": 2, "recording_version": 2, "simulation_version": 2, "mutations_enabled": true, "validation": "structural_client_replay_required",
				"chapters": [{"level_id": chapter.level_id, "level_version": chapter.level_version, "definition_hash": chapter.definition_hash, "premium": false}]}}
		if path == "/v2/rooms": return {"ok": true, "status": 200, "data": {"rooms": rooms.duplicate(true)}}
		for room: Dictionary in rooms:
			if path.get_file() == room.room_id: return {"ok": true, "status": 200, "data": room.duplicate(true)}
		return {"ok": false, "status": 404, "code": "room_not_found"}

func _initialize() -> void: _run.call_deferred()

func _check(okay: bool, label: String) -> void:
	checks += 1
	if okay: return
	failures += 1
	push_error("FAIL: %s (level-next %s)" % [label, "on" if offered else "held back"])

func _identity() -> Dictionary: return {"ready": true, "player_id": HOST, "epoch": 1}
func _transport(_method: int, _path: String, _body: Dictionary) -> Dictionary: return response

func _run() -> void:
	offered = Index.data(NEW_KEY).released
	_switch()
	_unlocks()
	_keepsake()
	_hard_marks()
	_solo_run()
	await _rooms()
	await _open_room()
	_duels()
	_replays()
	if not offered:
		_with_it_on("test_level_swap")
		_with_it_on("test_chapter_unlocks")
	print("LEVEL SWAP (level-next %s): %d checks, %d failures" % ["on" if offered else "held back", checks, failures])
	quit(1 if failures else 0)

func _with_it_on(suite: String) -> void:
	OS.set_environment(Index.OFFER_ENV, NEW)
	var said: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/%s.gd" % suite], said, true)
	OS.unset_environment(Index.OFFER_ENV)
	var log := "".join(said)
	print(log)
	_check(code == 0 and not log.contains("SCRIPT ERROR") and not log.contains("Parse Error"), suite + " passes with level-next on")

func _switch() -> void:
	_check(not OLD_KEY in Registry.keys() and Registry.retired_key(OLD_KEY) and Registry.retired_key(OLD + "@2"), "Every version of the old level is a retired one")
	_check(Index.standing(OLD) == NEW and Registry.standing_key(OLD_KEY) == NEW_KEY, "The new level stands for it")
	_check((NEW_KEY in Registry.shared_keys()) == offered and (NEW_KEY in Unlocks.chain()) == offered, "One switch offers the new level")
	_check(Cosmetics.item("lighthouse_lamp").unlock == NEW, "The hat kept its id and opens with the new level")
	var chain := Unlocks.chain()
	if offered: _check(chain.find(NEW_KEY) == chain.size() - 2, "It is where the old one was, before the last level")

## The ledger's rows of the old level's stages.
func _old_marks(mode: String, stages: int = 6) -> Array:
	var rows: Array = []
	for id: String in KeepsakeCatalog.gone_places(OLD).slice(0, stages):
		rows.append({"id": id, "solo": mode == "solo", "friend": mode == "friend"})
	return rows

func _unlocks() -> void:
	var chain := Unlocks.chain()
	var through := chain.slice(0, chain.find(Unlocks.chain_key(OLD_KEY)) + 2)
	_check(chain[-1].begins_with("turn-of-the-tide@") and through == chain, "The level after the old one is the last")
	for case: Array in [["solo", _old_marks("solo"), {}, []], ["with a friend", _old_marks("friend"), {}, []],
			["in Hard mode", [], {OLD_KEY: {"solo": true, "together": false}}, []], ["in Hard mode of an earlier version", [], {OLD + "@2": {"solo": false, "together": true}}, []],
			["in a finished room", [], {}, [OLD_KEY]]]:
		var state := Unlocks.progress(case[1], case[2], {}, true, case[3])
		_check(through.all(func(key: String) -> bool: return Unlocks.reached(key, state)), "Cleared %s in 0.9.0: what came after it stays open" % case[0])
	var half := Unlocks.progress(_old_marks("solo", 3), {}, {}, true)
	_check(not Unlocks.reached(chain[-1], half), "Half of it opens nothing after it")
	_check(Unlocks.chain_key(OLD_KEY) == (NEW_KEY if offered else chain[-2]), "It counts for the level in its place, or the one before while that is held back")
	if offered:
		_check(Unlocks.reached(NEW_KEY, Unlocks.progress([], {}, {NEW_KEY: true}, true)), "A player who had begun it may play the new one")

func _keepsake() -> void:
	var path := SCRATCH % "ledger"
	_forget(path)
	var marks := {}
	for row: Dictionary in _old_marks("solo"): marks[row.id] = {"solo": true, "friend": false}
	# As 0.9.0 saved it: every place of the old level solo.
	var ledger := Keepsakes.new(path)
	ledger.load_data()
	_check(ledger.adopt_earned(marks), "The old level's marks are kept: " + ledger.last_error)
	ledger = Keepsakes.new(path)
	ledger.load_data()
	var earned: Array = ledger.earned_descriptors()
	_check(not ledger.read_only and earned.size() == 6, "They are still there after a restart: %d" % earned.size())
	_check(OLD in ledger.solo_finished_levels() and not NEW in ledger.solo_finished_levels(), "The finish still waits for its own pay, and is not the new level's")
	var items: Array = States.states(States.entries(false), earned, {}, true, true).items
	var shown := items.filter(func(item: Dictionary) -> bool: return item.id == NEW)
	_check(shown.size() == int(offered) and not items.any(func(item: Dictionary) -> bool: return item.id == OLD), "Home has the new level's keepsake only while it is on")
	if offered:
		_check(shown[0].base and not shown[0].together and not shown[0].hard, "It stands on Home for who cleared the old level")
		_check(shown[0].stages.all(func(stage: Array) -> bool: return stage == [false, false]), "None of the new level's stages counts as done")
	_forget(path)

func _hard_marks() -> void:
	var path := SCRATCH % "hard"
	_forget(path)
	var hard := HardMode.new(path)
	_check(hard.adopt({OLD_KEY: {"solo": true, "together": true}}), "A cloud copy's old Hard mark is kept")
	var again := HardMode.new(path)
	_check(again.marks() == {OLD_KEY: {"solo": true, "together": true}}, "It is still there after a restart: %s" % [again.marks()])
	if offered:
		var item: Dictionary = States.states(States.entries(false), [], again.marks(), true, true).items.filter(func(each: Dictionary) -> bool: return each.id == NEW)[0]
		_check(item.hard and item.top, "The keepsake keeps its Hard looks")
	_forget(path)

## A run of the old level, finished and half played, where 0.9.0 left it.
func _solo_run() -> void:
	var old: String = Index.replaced()[OLD].journal
	var own := Registry.local_path(NEW_KEY)
	_forget(own)
	_forget(Journey.GONE_RUNS_TOLD)
	for pairs: int in [3, 6, 0]:
		_forget(old)
		_write(old, {"schema_version": 1, "generation": 4, "relay": _old_run(pairs)})
		var bytes := FileAccess.get_file_as_bytes(old)
		_check(Unlocks.touched().has(Unlocks.chain_key(OLD_KEY)), "Its save still says the player has been there")
		var journey := Journey.new(own, null, NEW_KEY)
		journey.load_data()
		_check(not journey.read_only and journey.last_error.is_empty() and journey.pairs().is_empty() and journey.stage_id() == "next-one", "With %d of 6 stages in the old save the new level starts at its first stage" % pairs)
		_check(journey.take_note() == (PlayerCopy.SAVE_BEFORE_UPDATE if pairs == 3 else ""), "Only a run under way is spoken of: %d" % pairs)
		_check(FileAccess.get_file_as_bytes(old) == bytes, "The old save stays as it was")
	# Once for each saved game: not again at every opening until a turn is saved.
	for opening: Array in [[3, "", "told already"], [2, PlayerCopy.SAVE_BEFORE_UPDATE, "another saved game"], [2, "", "told of that one too"]]:
		_forget(old)
		_write(old, {"schema_version": 1, "generation": 4, "relay": _old_run(opening[0])})
		var journey := Journey.new(own, null, NEW_KEY)
		journey.load_data()
		_check(journey.take_note() == opening[1], "The old save with %d stages: %s" % [opening[0], opening[2]])
	_forget(Journey.GONE_RUNS_TOLD)
	_forget(old)
	_forget(own)

func _old_run(pairs: int) -> Dictionary:
	var turn := {"level_id": OLD, "level_version": 3, "definition_hash": OLD_HASH}
	var done: Array = []
	for _index in pairs: done.append({"a": turn, "b": turn})
	return {"schema_version": 2, "simulation_version": 14, "level_id": OLD, "level_version": 3, "definition_hash": OLD_HASH, "pairs": done, "a": {}, "draft": {}}

func _listed_room(id: String, key: String, status: String = "your_turn") -> Dictionary:
	return {"room_id": id, "family": "relay", "api_version": 2, "chapter": {"id": key.get_slice("@", 0), "version": int(key.get_slice("@", 1))},
		"membership": {"host_id": HOST, "guest_id": GUEST, "you_are_host": true}, "status": status, "revision": 1,
		"remote_activity_sequence": 1, "activity_at": "2026-12-20T10:00:00Z"}

func _rooms() -> void:
	var api := Api.new()
	api.base_url += str(Time.get_ticks_usec())
	root.add_child(api)
	var client := Inbox.new(api, _identity, _transport)
	response = {"ok": true, "data": {"schema_version": 1, "rooms": [_listed_room(OLD_ROOM, OLD_KEY, "completed"), _listed_room(NEW_ROOM, "long-way-home@4")]}}
	_check(await client.refresh() and client.view().rooms.map(func(room: Dictionary) -> String: return str(room.room_id)) == [NEW_ROOM], "A room on the old level is off the list, the others stay")
	var marks := RoomMarks.marks(HOST)
	var state := Unlocks.progress([], {}, Unlocks.touched(marks.chapters, false), true, marks.finished)
	_check(Unlocks.reached(Unlocks.chain()[-1], state), "What the finished room opened stays open: %s" % marks)
	api.queue_free()
	_check(RoomsApi.error_message("unsupported_chapter", HTTPClient.METHOD_POST, "/v2/rooms/join", 422) == PlayerCopy.ROOM_BEFORE_UPDATE, "Joining a friend's room on it, from an app before this one, says to host a new room")

## The old room opened straight from a notification or a link.
func _open_room() -> void:
	var api := Api.new()
	root.add_child(api)
	api.rooms = [{"api_version": 2, "schema_version": 2, "room_id": OLD_ROOM, "revision": 3, "branch": 0, "stage_index": 1, "level_id": OLD, "level_version": 3, "definition_hash": OLD_HASH,
		"host_id": HOST, "guest_id": GUEST, "active_role": "a", "updated_at": "2026-12-27T00:00:00Z"}]
	var store := Store.new()
	store.values["relay-lobby-v2:" + HOST] = {"schema_version": 1, "owner_player_id": HOST, "room_ids": [OLD_ROOM], "last_room": OLD_ROOM, "pending": {}}
	var session := Session.new(api, _identity, store)
	_check(await session.load_lobby() and session.room_ids().is_empty(), "The friends screen loads without it: " + session.last_error)
	_check(await session.prepare_archived_navigation() and session.last_room().is_empty(), "It is no longer the room to go back to")
	_check(not await session.open_room(OLD_ROOM) and session.last_error == PlayerCopy.ROOM_BEFORE_UPDATE, "Opening it says to host a new room: " + session.last_error)
	# A room it was still asking for when the app was closed, and then updated.
	var body := {"idempotency_key": "00000000-0000-4000-8000-000000000001", "level_id": OLD, "level_version": 3, "definition_hash": OLD_HASH}
	store.values["relay-lobby-v2:" + HOST] = {"schema_version": 1, "owner_player_id": HOST, "room_ids": [], "last_room": "", "pending":
		{"path": "/v2/rooms", "body": body, "request_hash": Canonical.digest({"path": "/v2/rooms", "body": body})}}
	session = Session.new(api, _identity, store)
	_check(await session.load_lobby(), "An ask for one that never got its answer does not hold up the friends screen: " + session.last_error)
	api.queue_free()

func _duels() -> void:
	var duel := {"schema_version": 1, "duel_id": "d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0", "kind": "friend", "board": OLD_KEY, "status": "running", "steps": 12,
		"created_ms": 1, "accepted_ms": 2, "updated_ms": 3, "mine": 0, "ghost": null, "result": null, "eligible": true,
		"sides": [
			{"members": [HOST, GUEST], "you": true, "steps": 3, "ticks": 3240, "turn": 0, "finished": false, "left": false, "check": "none", "room_id": OLD_ROOM, "invite_code": "abcdefabcdefabcdefab", "hosting": true},
			{"members": ["FFFFFFFFFFFFFFFFFFFFFF", null], "you": false, "steps": 2, "ticks": 2760, "turn": 1, "finished": false, "left": false, "check": "none"}]}
	var lobby := Duels.valid_lobby({"schema_version": 1, "party": {"partner": GUEST, "intact": true, "invites_in": [], "invite_out": null}, "duels": [duel]})
	_check(not lobby.is_empty() and lobby.duels.is_empty(), "A duel on it is not in the lobby")

func _replays() -> void:
	var store := Store.new()
	var room := "chapter:" + OLD_ROOM
	store.values["shared-replays:" + HOST + ":index"] = {"schema_version": 1, "owner": HOST, "rooms": {
		room: {"family": "chapter", "room_id": OLD_ROOM, "host_id": HOST, "guest_id": GUEST, "chapter_key": OLD_KEY, "title": "Old"}}}
	store.values["shared-replays:" + HOST + ":" + room] = {"schema_version": 1, "owner": HOST, "entries": {}}
	var api := Api.new()
	root.add_child(api)
	var collection := Collection.new(api, _identity, store, Store.new())
	_check(collection.rooms().is_empty() and collection.last_error.is_empty(), "Its saved replays are gone from the list with no error: " + collection.last_error)
	api.queue_free()

func _write(path: String, value: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()

## Removes every file a suite's save left.
func _forget(path: String) -> void:
	var folder := path.get_base_dir() + ("" if path.get_base_dir().ends_with("/") else "/")
	for file: String in DirAccess.get_files_at(folder):
		if file.begins_with(path.get_file().get_basename()): DirAccess.remove_absolute(folder + file)
