extends SceneTree
## 0.9.1: rooms, duels and saved replays on a level version that is no longer in the game are left out of every
## list and cache (Registry.retired_key). Solo saves and progress are not touched here (relay_journey.gd sets a
## retired solo run aside by itself).
const Registry = preload("res://services/chapter_registry.gd")
const Inbox = preload("res://services/room_inbox_client.gd")
const Duels = preload("res://services/duels_client.gd")
const Collection = preload("res://services/shared_replay_collection.gd")
const Unlocks = preload("res://services/chapter_unlocks.gd")
const Marks = preload("res://services/retired_room_marks.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const OLD_ROOM := "OOOOOOOOOOOOOOOOOOOOOO"
const NEW_ROOM := "NNNNNNNNNNNNNNNNNNNNNN"
var checks := 0
var failures := 0
var response: Dictionary = {}

class Store extends RefCounted:
	var values: Dictionary = {}
	var removed: Array[String] = []
	func load_scope(scope: String) -> Dictionary: return {"ok": true, "found": values.has(scope), "value": values.get(scope, {}).duplicate(true)}
	func save_scope(scope: String, value: Dictionary) -> bool:
		values[scope] = value.duplicate(true)
		return true
	func save_game(scope: String, value: Dictionary) -> Dictionary:
		save_scope(scope, value)
		return {"ok": true}
	func remove_scope(scope: String) -> bool:
		removed.append(scope)
		values.erase(scope)
		return true

class Api extends Node:
	var player_id := HOST
	var device_token := "synthetic-token"
	var base_url := "https://synthetic.invalid"
	var busy := false

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error("FAIL: " + label)

func _identity() -> Dictionary: return {"ready": true, "player_id": HOST, "epoch": 1}
func _transport(_method: int, _path: String, _body: Dictionary) -> Dictionary: return response

func _server_room(id: String, level: String, version: int) -> Dictionary:
	return {"room_id": id, "family": "relay", "api_version": 2, "chapter": {"id": level, "version": version},
		"membership": {"host_id": HOST, "guest_id": GUEST, "you_are_host": true}, "status": "your_turn", "revision": 1,
		"remote_activity_sequence": 1, "activity_at": "2026-12-01T10:00:00Z"}

func _run() -> void:
	_registry()
	await _inbox()
	_duels()
	_replays()
	await _unlock_kept()
	print("retired versions: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _registry() -> void:
	_check(Registry.retired_key("first-steps@1") and Registry.retired_key("relay-isles@2"), "an earlier version of an offered level is retired")
	_check(not Registry.retired_key(Registry.FIRST_STEPS) and not Registry.retired_key(Registry.RELAY), "the latest versions are not retired")
	_check(not Registry.retired_key("first-steps@9") and not Registry.retired_key("no-such-level@1") and not Registry.retired_key("unknown") and not Registry.retired_key(""), "a newer app's version, an unknown level and a placeholder are not retired")
	_check(Registry.retired_version({"level_id": "first-steps", "level_version": 1}) and not Registry.retired_version({"level_id": "first-steps", "level_version": 2}) and not Registry.retired_version({}), "a room dictionary reads by its level id and version")

func _inbox() -> void:
	var api := Api.new()
	api.base_url += str(Time.get_ticks_usec())
	root.add_child(api)
	var client := Inbox.new(api, _identity, _transport)
	response = {"ok": true, "data": {"schema_version": 1, "rooms": [_server_room(OLD_ROOM, "first-steps", 1), _server_room(NEW_ROOM, "long-way-home", 3)]}}
	_check(await client.refresh(), "the inbox refreshes")
	var listed: Array = client.view().rooms.map(func(room: Dictionary) -> String: return str(room.room_id))
	_check(listed == [NEW_ROOM], "a room on a retired version is not listed: " + str(listed))
	_check(client.listed().size() == 1, "nor kept in the saved list")
	# A cache saved by an older build still holds it: a new client drops it at load, and the local history never lists it.
	var cached := Inbox.new(api, _identity, _transport)
	cached._rooms = [client._normalize_room(_server_room(OLD_ROOM, "first-steps", 1)), client._normalize_room(_server_room(NEW_ROOM, "long-way-home", 3))]
	cached._bind(true)
	cached._save()
	var reread := Inbox.new(api, _identity, _transport)
	reread._bind(true)
	_check(reread.listed().size() == 1 and reread.listed()[0].room_id == NEW_ROOM, "an older cache's retired room is dropped at load")
	var history := Inbox.new(api, _identity, _transport)
	history.local = func() -> Array: return [client._normalize_room(_server_room(OLD_ROOM, "first-steps", 1))]
	response = {"ok": false}
	_check(history.view().rooms.all(func(room: Dictionary) -> bool: return room.room_id != OLD_ROOM), "this phone's own history never lists a retired room")
	api.queue_free()

func _duels() -> void:
	var view := {"schema_version": 1, "duel_id": "d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0", "kind": "friend", "board": "first-steps@1", "status": "running", "steps": 12,
		"created_ms": 1, "accepted_ms": 2, "updated_ms": 3, "mine": 0, "ghost": null, "result": null, "eligible": true,
		"sides": [
			{"members": [HOST, GUEST], "you": true, "steps": 3, "ticks": 3240, "turn": 0, "finished": false, "left": false, "check": "none", "room_id": OLD_ROOM, "invite_code": "abcdefabcdefabcdefab", "hosting": true},
			{"members": ["FFFFFFFFFFFFFFFFFFFFFF", null], "you": false, "steps": 2, "ticks": 2760, "turn": 1, "finished": false, "left": false, "check": "none"}]}
	var current := view.duplicate(true)
	current.board = Runs.board_key(Registry.LIGHTHOUSE)
	current.duel_id = "e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0"
	var lobby := Duels.valid_lobby({"schema_version": 1, "party": {"partner": GUEST, "intact": true, "invites_in": [], "invite_out": null}, "duels": [view, current]})
	_check(not lobby.is_empty() and lobby.duels.size() == 1 and lobby.duels[0].board == current.board, "a duel on a retired version is not in the lobby, the current one stays")

func _replays() -> void:
	var store := Store.new()
	var old_key := "chapter:" + OLD_ROOM
	var new_key := "chapter:" + NEW_ROOM
	var rooms := {
		old_key: {"family": "chapter", "room_id": OLD_ROOM, "host_id": HOST, "guest_id": GUEST, "chapter_key": "first-steps@1", "title": "First Steps"},
		new_key: {"family": "chapter", "room_id": NEW_ROOM, "host_id": HOST, "guest_id": GUEST, "chapter_key": Registry.FIRST_STEPS, "title": "First Steps"}}
	store.values["shared-replays:" + HOST + ":index"] = {"schema_version": 1, "owner": HOST, "rooms": rooms}
	store.values["shared-replays:" + HOST + ":" + old_key] = {"schema_version": 1, "owner": HOST, "entries": {}}
	var api := Api.new()
	root.add_child(api)
	var collection := Collection.new(api, _identity, store, Store.new())
	var listed: Array = collection.rooms().map(func(room: Dictionary) -> String: return str(room.room_id))
	_check(listed == [NEW_ROOM], "a saved room on a retired version no longer holds the collection or lists: " + str(listed) + " " + collection.last_error)
	_check(not store.values["shared-replays:" + HOST + ":index"].rooms.has(old_key), "the saved index is rewritten without it")
	_check(store.removed.has("shared-replays:" + HOST + ":" + old_key), "its cached replays are removed")
	api.queue_free()

## A player whose only clear of a chapter was in a retired-version room keeps the next chapter open after the prune.
func _unlock_kept() -> void:
	var chain := Unlocks.chain()
	var level := chain[0].get_slice("@", 0)
	var owner := "UUUUUUUUUUUUUUUUUUUUUU"
	var api := Api.new()
	api.player_id = owner
	api.base_url += str(Time.get_ticks_usec())
	root.add_child(api)
	var identity := func() -> Dictionary: return {"ready": true, "player_id": owner, "epoch": 1}
	var finished_room := _server_room(OLD_ROOM, level, 0)
	finished_room.status = "completed"
	finished_room.membership.host_id = owner
	var before := Marks.marks(owner)
	_check(before.chapters.is_empty() and before.finished.is_empty(), "no marks before the prune")
	# An older build's cache holds the finished retired room; the new build drops it at load and keeps what it gave.
	var older := Inbox.new(api, identity, _transport)
	older._bind(true)
	older._rooms = [older._normalize_room(finished_room)]
	older._save()
	var newer := Inbox.new(api, identity, _transport)
	newer._bind(true)
	_check(newer.listed().is_empty(), "the retired room is gone from the list")
	var marks := Marks.marks(owner)
	var state := Unlocks.progress([], {}, Unlocks.touched(marks.chapters, false), false, marks.finished)
	_check(Unlocks.reached(chain[1], state), "the next chapter stays open: " + str(marks))
	var stranger := Marks.marks("VVVVVVVVVVVVVVVVVVVVVV")
	_check(not Unlocks.reached(chain[1], Unlocks.progress([], {}, Unlocks.touched(stranger.chapters, false), false, stranger.finished)), "another player gets nothing from it")
	api.queue_free()
