extends SceneTree
## In-game notices (services/in_game_notices.gd, presentation/redo_home_card.gd read gap): a friend's turn is told once
## per turn per room, never for the open room, a duel room, an old turn or a turn the friend did not play; several
## at once make one line; invites and requests are told once; Home reads the room list at most once a minute; nothing
## reads the Turn notifications setting.
const Notices = preload("res://services/in_game_notices.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const RedoHomeCard = preload("res://presentation/redo_home_card.gd")
const PATH := "user://test-in-game-notices.json"

class FakeClient extends RefCounted:
	var busy := false
	var reads := 0
	func refresh() -> bool:
		reads += 1
		return true
	func view() -> Dictionary: return {"rooms": []}
	func duel_invites() -> Array: return []

class FakeHub extends RefCounted:
	var client := FakeClient.new()
	func rooms_client() -> RefCounted: return client

class FakeHost extends Node:
	var mode := "home"
	var application_backgrounded := false
	var room_hub_flow := FakeHub.new()
	func _relay_identity() -> Dictionary: return {"ready": true}
	func _top_modal() -> Control: return null
	func _friends_client(_make: bool = true) -> RefCounted: return null

var checks := 0
var failures := 0

func _initialize() -> void:
	_clean()
	var now := Time.get_unix_time_from_system()
	var notices := Notices.new()
	notices.seen_path = PATH
	var rooms := [_room("a", "your_turn", 3, now), _room("b", "waiting_for_their_turn", 2, now), _room("c", "your_turn", 0, now), _room("d", "your_turn", 1, now - Notices.TURN_FRESH_SEC - 60), _room("open", "your_turn", 1, now), _room("duel", "your_turn", 1, now)]
	var skip := func(room_id: String) -> bool: return room_id in ["open", "duel"]
	_check(notices.collect_turns("p1", rooms, now, skip) == 1, "Only a fresh friend turn outside the open and duel rooms is news")
	_check(notices.collect_turns("p1", rooms, now, skip) == 0, "The same turn is told once")
	rooms[0].remote_activity_sequence = 4
	_check(notices.collect_turns("p1", rooms, now, skip) == 1, "The friend's next turn in that room is news again")
	_check(notices.collect_turns("p2", [rooms[0]], now, skip) == 1, "Another player has not been told")
	# Not in that room, never twice: a turn kept as seen for the open room does not come back after leaving it.
	_check(notices.collect_turns("p1", rooms, now) == 0, "The open room's turn was kept as seen")
	# A room at revision 1 has had the friend's join only (a public match just found): nobody has played.
	var joined := _room("j", "your_turn", 1, now)
	joined.revision = 1
	_check(notices.collect_turns("p1", [joined], now) == 0, "A friend's join is not a turn they played")
	joined.revision = 2
	joined.remote_activity_sequence = 2
	_check(notices.collect_turns("p1", [joined], now) == 1, "Their first turn in that room is news")
	notices.clear()
	notices.collect_turns("p1", [_room("x", "your_turn", 1, now)], now)
	_check(notices.take(false).is_empty() and not notices.empty(), "Nothing shows while not ready")
	var one := notices.take(true, func(_id: String, _seq: int) -> bool: return true)
	_check(one.line == PlayerCopy.YOUR_TURN_TOAST and one.many == 1 and one.room_id == "x", "One turn: its own line")
	notices.collect_turns("p1", [_room("y", "your_turn", 1, now), _room("z", "your_turn", 1, now)], now)
	var many := notices.take(true, func(_id: String, _seq: int) -> bool: return true)
	_check(many.line == PlayerCopy.YOUR_TURN_MANY % 2 and many.many == 2, "Two turns collapse into one line")
	notices.collect_turns("p1", [_room("w", "your_turn", 1, now)], now)
	_check(notices.take(true, func(_id: String, _seq: int) -> bool: return false).is_empty(), "A turn played meanwhile is dropped")
	notices.add({"kind": Notices.PLAIN, "line": "Gone", "key": "k"})
	notices.add({"kind": Notices.PLAIN, "line": "Gone", "key": "k"})
	notices.add({"kind": Notices.REQUEST, "line": "Sam wants to be friends", "key": "r"})
	_check(notices.take(true).line == PlayerCopy.NOTICES_MANY % 2, "Mixed notices collapse, the same key waiting once")
	# Invites: once each; held (Home's card shows it) is kept as seen and queues nothing.
	var invites := [{"from": "f1", "at": 10}]
	var name_of := func(_id: String) -> String: return "Sam"
	_check(notices.collect_invites("p1", invites, name_of, true) == 0 and notices.collect_invites("p1", invites, name_of) == 0, "An invite Home's card showed is not told again")
	invites.append({"from": "f2", "at": 11})
	_check(notices.collect_invites("p1", invites, name_of) == 1 and notices.take(true).line == PlayerCopy.DUELS_PARTY_INVITED % "Sam", "A new invite is told once, by name")
	_check(Notices.request_line(["Sam"]) == PlayerCopy.FRIEND_WANTS_TOAST % "Sam" and Notices.request_line(["a", "b"]) == PlayerCopy.FRIEND_REQUESTS_MANY % 2 and Notices.request_line([]) == PlayerCopy.FRIEND_REQUEST_SOME, "Friend request lines")
	# A duel's partner who left: told once, from the read, whatever the push setting.
	var told: Array = []
	var ExpiredGames: Variant = load("res://services/expired_games.gd")
	ExpiredGames.listener = func(kind: String, _extra: Dictionary) -> void: told.append(kind)
	var left_rooms := [{"room_id": "dr", "partner_left": true}, {"room_id": "fr", "partner_left": true}, {"room_id": "dr2"}]
	var duel_room := func(id: String) -> String: return "friend" if id.begins_with("dr") else ""
	_check(notices.tell_left("p1", left_rooms, duel_room) == 1 and notices.tell_left("p1", left_rooms, duel_room) == 0 and told == [ExpiredGames.QUEUE_ROOM_LEFT], "A duel partner who left is told once from the list read")
	ExpiredGames.listener = Callable()
	# The setting is never read: push off (the default) changes nothing above, and the module names no setting.
	_check(not FileAccess.get_file_as_string("res://services/in_game_notices.gd").contains("turn_notifications"), "No Turn notifications dependence")
	# Home reads the room list when shown, at most once a minute.
	var host := FakeHost.new()
	var card := RedoHomeCard.new(host)
	var client: FakeClient = host.room_hub_flow.client
	await card.read_soon()
	await card.read_soon()
	_check(client.reads == 1, "Two Home shows within a minute read once")
	card._last_read_ms -= RedoHomeCard.READ_GAP_MS
	await card.read_soon()
	_check(client.reads == 2, "A minute later Home reads again")
	host.mode = "friends"
	card._last_read_ms -= RedoHomeCard.READ_GAP_MS
	await card.read_soon()
	_check(client.reads == 2, "Off Home nothing is read")
	# The shared pop-up's check and cross (match found, your turn): thumb sized, the check runs the action, the cross declines at once.
	var Toast: Variant = load("res://presentation/toast.gd")
	var toast: CanvasLayer = Toast.new()
	root.add_child(toast)
	var log: Array = []
	toast.post("Match found", null, "Accept", func() -> void: log.append("yes"), Callable(), func() -> void: log.append("no"), "Decline")
	await process_frame
	_check(toast._yes.visible and toast._no.visible and not toast._action.visible, "A line with a decline wears the check and the cross, not the text button")
	_check(toast._yes.size.x >= 64.0 and toast._yes.size.y >= 64.0 and toast._no.size.x >= 64.0 and toast._yes.icon != null and toast._no.icon != null, "Both buttons are at least 64 px with an icon")
	_check(toast._yes.accessibility_name.begins_with("Accept") and toast._no.accessibility_name.begins_with("Decline"), "Accessibility labels say Accept and Decline")
	toast._no.pressed.emit()
	_check(log == ["no"] and not toast.showing(), "The cross declines once and closes the line")
	toast.post("Your turn", null, "Open", func() -> void: log.append("open"), Callable(), func() -> void: pass, "Dismiss")
	toast._yes.pressed.emit()
	_check(log == ["no", "open"] and not toast.showing(), "The check runs the action and closes the line")
	toast.post("Plain", null, "View", func() -> void: pass)
	_check(toast._action.visible and not toast._yes.visible, "A line without a decline keeps its text button")
	toast.free()
	host.free()
	_clean()
	print("IN GAME NOTICES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _room(id: String, status: String, sequence: int, at: float) -> Dictionary:
	return {"room_id": id, "status": status, "remote_activity_sequence": sequence, "activity_at": int(at)}

func _clean() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + what)
		print("FAIL: ", what)
