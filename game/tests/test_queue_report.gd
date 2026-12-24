extends SceneTree
## Report on a stranger a queue match made (owner, 2026-12-13): the room's menu offers it only for a room the queue's
## match made, never for a friend's room; the paused join says the existing public-games line. Synthetic ids only.
const QueueClient = preload("res://services/queue_client.gd")
const QueueKit = preload("res://presentation/queue_kit.gd")
const Hub = preload("res://presentation/room_hub_screen.gd")
const Registry = preload("res://services/chapter_registry.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const PublicFlow = preload("res://presentation/duels/public_duels_flow.gd")
const QueuePick = preload("res://presentation/queue_pick.gd")
const ChapterUnlocks = preload("res://services/chapter_unlocks.gd")
const Runs = preload("res://services/leaderboard_runs.gd")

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
	_check(QueueKit.join_refusal("queue_limit_reached", 5) == PlayerCopy.QUEUE_FULL % 5 and QueueKit.join_refusal("x", 5) == PlayerCopy.QUEUE_FAILED and QueueKit.join_refusal("x", 5, PlayerCopy.ERR_UNREACHED) == PlayerCopy.ERR_UNREACHED and QueueKit.join_refusal("public_paused", 5, PlayerCopy.ERR_UNREACHED) == PlayerCopy.PUBLIC_PAUSED, "Other refusals keep their words")
	# Every queue refusal the server gives with a known code has its own words, never the vague retry line.
	var words := {"terms_acceptance_required": PlayerCopy.PUBLIC_RULES_FIRST, "full_journey_required": PlayerCopy.QUEUE_FULL_JOURNEY, "chapter_not_open": PlayerCopy.QUEUE_NOT_OPEN,
		"public_duels_off": PlayerCopy.PUBLIC_TURN_ON_FIRST, "chapter_creation_disabled": PlayerCopy.DUELS_CHAPTER_CLOSED}
	for code: String in words:
		_check(QueueKit.join_refusal(code, 5) == words[code] and words[code] != PlayerCopy.QUEUE_FAILED, "The %s refusal says its own words" % code)
	# The rules refusal opens the rules card (public_duels_flow rules_stopped) and nothing else does.
	_check(PublicFlow.rules_stop("terms_acceptance_required") and not PublicFlow.rules_stop("full_journey_required"), "Only the rules refusal opens the rules card")
	# Paid levels are not offered to a player without Full Journey: locked in the pick, and left out of Pick all.
	var chain: Array = ChapterUnlocks.chain()
	var offered: Array = chain.filter(func(key: String) -> bool: return not Runs.board_key(key).is_empty())
	var all_done := ChapterUnlocks.progress(chain, {}, {}, false)
	var open_without: Array = offered.filter(func(key: String) -> bool: return ChapterUnlocks.open(key, all_done))
	var paid_keys: Array = offered.filter(func(key: String) -> bool: return bool(Registry.descriptor(key).get("premium", false)))
	_check(not paid_keys.is_empty() and paid_keys.all(func(key: String) -> bool: return not open_without.has(key)), "Without Full Journey every paid level is closed, even after finishing the chain")
	var picked := QueuePick.start_picked(offered, open_without)
	_check(not picked.is_empty() and paid_keys.all(func(key: String) -> bool: return not picked.has(key)), "Pick all leaves the paid levels out without Full Journey")
	await _rules_then_queue()
	var locked: Array = QueuePick.entries(offered, open_without, func(key: String) -> String: return key).filter(func(item: Dictionary) -> bool: return item.locked)
	var locked_keys: Array = locked.map(func(item: Dictionary) -> String: return str(item.key))
	_check(paid_keys.all(func(key: String) -> bool: return locked_keys.has(key)), "The paid levels show locked in the pick")
	print("QUEUE REPORT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Accepting the rules goes on to what was tapped, with no Duels screen open (the room hub's Queue).
class AcceptingRules extends PublicFlow:
	func _safety() -> RefCounted: return RefCounted.new()
	func _rules_entry(_safety_client: RefCounted) -> bool: return true

class ClosedDuels extends Node:
	func is_open() -> bool: return false

func _rules_then_queue() -> void:
	var duels := ClosedDuels.new()
	var flow := AcceptingRules.new(duels)
	var queued: Array = []
	_check(flow.rules_stopped({"ok": false, "code": "terms_acceptance_required"}, func() -> void: queued.append(true)), "The rules refusal is taken")
	await process_frame
	_check(queued.size() == 1, "Accept and join joins the queue from the room hub")
	duels.free()
