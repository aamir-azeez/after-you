extends SceneTree
## Report on a stranger a queue match made (owner, 2026-12-13): the room's menu offers it only for a room the queue's
## match made, never for a friend's room; the paused join says the existing public-games line. Synthetic ids only.
const QueueClient = preload("res://services/queue_client.gd")
const QueueKit = preload("res://presentation/queue_kit.gd")
const Hub = preload("res://presentation/room_hub_screen.gd")
const Registry = preload("res://services/chapter_registry.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

const ME := "qqqqqqqqqqqqqqqqqqqqqq"
const STRANGER := "AAAAAAAAAAAAAAAAAAAAAA"
const FRIEND := "BBBBBBBBBBBBBBBBBBBBBB"

var checks := 0
var failures := 0

class Api extends Node:
	var base_url := "https://report.example.test"
	var player_id := ME
	var entries: Array = []
	func request_json(_method: int, _path: String, _body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		return {"ok": true, "status": 200, "data": {"entries": entries, "limit": 5.0}}

class Inbox extends RefCounted:
	var rooms: Array = []
	func view() -> Dictionary: return {"rooms": rooms, "stale": false, "error": ""}
	func unread(_room: Dictionary) -> bool: return false
	func confirm_room_rendered(_version: int, _id: String) -> bool: return false
	func refresh() -> bool: return true

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _room(id: String, partner: String) -> Dictionary:
	var key: String = Registry.keys()[0]
	return {"api_version": 2, "room_id": id, "chapter_key": key, "chapter_title": str(Registry.descriptor(key).title), "member_ids": [ME, partner], "status": "completed", "part": 2, "stage_count": 2}

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var key: String = Registry.keys()[0]
	var api := Api.new()
	root.add_child(api)
	var client := QueueClient.new(api, ME)
	api.entries = [{"entry_id": "q1", "state": "matched", "refunded": false, "levels": [key], "members": [ME, STRANGER], "match": {"match_id": "m1", "level": key, "room_id": "matchroom", "duel_id": "", "members": [ME, STRANGER], "expires_in_ms": 1000.0}}]
	await client.read("friend")
	_check(client.stranger_room("friend", "matchroom"), "A room the queue's match made is a stranger's room")
	_check(not client.stranger_room("friend", "friendroom") and not client.stranger_room("friend", ""), "Any other room is not")
	_check(not client.stranger_room("duel", "matchroom"), "Each mode keeps its own matches")
	api.entries = []
	await client.read("friend")
	_check(client.stranger_room("friend", "matchroom"), "The room stays a stranger's after its entry leaves the list")

	var inbox := Inbox.new()
	inbox.rooms = [_room("matchroom", STRANGER), _room("friendroom", FRIEND)]
	var hub := Hub.new()
	hub.client = inbox
	hub.stranger_room = func(room: Dictionary) -> bool: return client.stranger_room("friend", str(room.room_id))
	root.add_child(hub)
	await process_frame
	var asked: Array = []
	hub.report_requested.connect(func(room: Dictionary) -> void: asked.append(room.room_id))
	var ids_a: Array = hub._menu_rows(inbox.rooms[0]).map(func(row: Dictionary) -> String: return str(row.id))
	var ids_b: Array = hub._menu_rows(inbox.rooms[1]).map(func(row: Dictionary) -> String: return str(row.id))
	_check(ids_a.has("report") and not ids_b.has("report"), "Report shows in the stranger's room menu and not in the friend's: %s %s" % [ids_a, ids_b])
	var button := Button.new()
	hub.add_child(button)
	hub.open_room_menu(inbox.rooms[0], button)
	await process_frame
	_check(hub.room_menu() != null, "The menu opens")
	if hub.room_menu() != null: hub.room_menu().chosen.emit("report")
	_check(asked == ["matchroom"], "Choosing Report asks the flow to report that room: %s" % [asked])
	hub.queue_free()

	_check(QueueKit.join_refusal("public_paused", 5) == PlayerCopy.PUBLIC_PAUSED, "A paused join says the public-games line")
	_check(QueueKit.join_refusal("queue_limit_reached", 5) == PlayerCopy.QUEUE_FULL % 5 and QueueKit.join_refusal("x", 5) == PlayerCopy.QUEUE_FAILED, "Other refusals keep their words")
	print("QUEUE REPORT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
