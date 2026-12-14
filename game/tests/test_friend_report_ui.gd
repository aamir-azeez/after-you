extends SceneTree
## Report on a friend's profile (presentation/friends_flow.gd can_report_friend, safety_screen.gd friend_id):
## - it shows only for an accepted friend while the server sends `friend_report_version` 1;
## - the page opens on the reasons, a reason sends client.report_friend and says it was received;
## - a refused send (no longer friends) says so and leaves Report usable: nothing stays saved, so it can go again.
const Client = preload("res://services/safety_client.gd")
const Store = preload("res://services/safety_store.gd")
const Screen = preload("res://presentation/safety_screen.gd")
const FriendsFlow = preload("res://presentation/friends_flow.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const OWNER := "HHHHHHHHHHHHHHHHHHHHHH"
const PEER := "GGGGGGGGGGGGGGGGGGGGGG"

class FlowHost extends Node:
	var relay_session: RefCounted
	var application_backgrounded := false
	func _init(session: RefCounted) -> void:
		relay_session = session

var checks := 0
var failures := 0
var refuse := false
var posts: Array = []

func _initialize() -> void: _run.call_deferred()

func _check(value: bool, text: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(text)

func _transport(_method: int, path: String, body: Dictionary) -> Dictionary:
	await process_frame
	var data: Dictionary = {}
	if path == "/v1/safety/config":
		data = {"schema_version": 1, "enforced": true, "terms_version": Client.TERMS_VERSION, "privacy_path": "/privacy", "deletion_path": "/account-deletion", "rules_path": "/community-rules"}
	elif path == "/v1/safety/terms":
		data = {"schema_version": 1, "terms_version": Client.TERMS_VERSION, "accepted": true, "accepted_at": "2026-09-16T00:00:00.000Z"}
	elif path == "/v1/safety/blocks":
		data = {"schema_version": 1, "blocked_players": []}
	elif path == "/v1/safety/report":
		posts.append(body.duplicate(true))
		if refuse: return {"ok": false, "status": 403, "code": "report_needs_match"}
		var material := body.duplicate(true)
		material.merge({"operation": "safety_report", "reporter_id": OWNER})
		data = {"schema_version": 1, "received": true, "report_id": (OWNER + ":" + str(body.idempotency_key)).sha256_text(), "request_hash": Canonical.digest(material)}
	return {"ok": true, "status": 200, "data": data}

func _identity() -> Dictionary:
	return {"ready": true, "player_id": OWNER, "epoch": 1}

func _button(node: Node, words: String) -> Button:
	for child: Node in node.find_children("*", "Button", true, false):
		if (child as Button).text == words: return child
	return null

func _text(node: Node) -> String:
	var all := ""
	for child: Node in node.find_children("*", "Label", true, false): all += (child as Label).text + "\n"
	return all

func _settle(screen: Node) -> void:
	for _i in 20:
		await process_frame
	while screen._busy: await process_frame

func _screen(client: RefCounted) -> CanvasLayer:
	var screen: CanvasLayer = Screen.new(client)
	screen.friend_id = PEER
	root.add_child(screen)
	await _settle(screen)
	return screen

func _run() -> void:
	# Shown with the capability for an accepted friend, hidden without it or for anyone else.
	var session: RefCounted = load("res://services/relay_online_session.gd").new(null, func() -> Dictionary: return {}, RefCounted.new())
	var flow := FriendsFlow.new(FlowHost.new(session))
	var friend := {"player_id": PEER, "status": "accepted"}
	for item: Array in [[{}, false], [{"profiles_version": 1.0}, false], [{"friend_report_version": 1.0}, true], [{"friend_report_version": 2.0}, false], [{"friend_report_version": true}, false]]:
		session.capabilities = item[0]
		_check(flow.can_report_friend(friend) == item[1], "Capability %s: Report %s" % [item[0], item[1]])
	session.capabilities = {"friend_report_version": 1.0}
	_check(not flow.can_report_friend({"player_id": PEER, "status": "pending"}) and not flow.can_report_friend({}), "Not for a pending request or no row")
	# Anyone met in a match with a known id has it too (the server takes them for 30 days); a seat ref or empty id does not.
	_check(flow.can_report_player(PEER) and not flow.can_report_player("") and not flow.can_report_player("room:abc:guest"), "Report shows for a played-with player's id only")
	session.capabilities = {}
	_check(not flow.can_report_player(PEER), "Not without the server capability")
	# A public duel's stranger goes by seat: only with the seat capability and a known duel and seat.
	var seat := {"board": "relay-isles@3", "duel_id": "ab12".repeat(8), "seat": 1}
	session.capabilities = {"friend_report_version": 1.0}
	_check(not flow.can_report_seat(seat), "No seat report without seat_report_version")
	session.capabilities = {"seat_report_version": 1.0}
	_check(flow.can_report_seat(seat) and not flow.can_report_seat({}), "Seat report shows with the capability and a seat")
	session.capabilities = {"friend_report_version": 1.0}
	flow.host.free()
	flow.free()

	var store := Store.new("user://friend-report-ui-" + str(Time.get_ticks_usec()))
	var client := Client.new(null, _identity, store, _transport)
	# Success: the reasons first, a reason sends the friend report, and the page says it was received.
	var screen := await _screen(client)
	_check(_button(screen, "Threats or harassment") != null and _text(screen).contains(PlayerCopy.SAFETY_SCREEN_25F225BDB8EB), "It opens on the reasons")
	_button(screen, "Threats or harassment").pressed.emit()
	await _settle(screen)
	_check(posts.size() == 1 and posts[0].room_family == "friend" and posts[0].room_id == PEER and posts[0].reason == "harassment", "The reason goes as a friend report")
	_check(_text(screen).contains(PlayerCopy.SAFETY_SCREEN_258F2B933FD3) and client.pending_report().is_empty(), "It says the report was received")
	screen.close()
	# Failure: no recent match says so, nothing stays saved, and Report can be used again.
	refuse = true
	screen = await _screen(client)
	_button(screen, "Other inappropriate content").pressed.emit()
	await _settle(screen)
	_check(_text(screen).contains(PlayerCopy.PROFILE_REPORT_NEEDS_MATCH) and client.pending_report().is_empty(), "No recent match is said, and nothing stays saved")
	screen.close()
	refuse = false
	screen = await _screen(client)
	_button(screen, "Hateful content").pressed.emit()
	await _settle(screen)
	_check(posts.size() == 3 and _text(screen).contains(PlayerCopy.SAFETY_SCREEN_258F2B933FD3), "Report goes again after a refused send")
	screen.close()
	# By seat: the same card and lines, the seat form goes out, and a refusal says the same thing.
	var seat_screen: CanvasLayer = Screen.new(client)
	seat_screen.seat_report = {"board": "relay-isles@3", "duel_id": "ab12".repeat(8), "seat": 1}
	root.add_child(seat_screen)
	await _settle(seat_screen)
	_check(_button(seat_screen, "Threats or harassment") != null and _text(seat_screen).contains(PlayerCopy.SAFETY_SCREEN_25F225BDB8EB), "The seat report opens on the same reasons")
	_button(seat_screen, "Threats or harassment").pressed.emit()
	await _settle(seat_screen)
	_check(posts[-1].room_family == "duel" and posts[-1].duel.seat == 1 and not str(posts[-1]).contains(PEER) and _text(seat_screen).contains(PlayerCopy.SAFETY_SCREEN_258F2B933FD3), "The seat goes as a duel report with no player id, and it says received")
	seat_screen.close()
	print("Friend report ui: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
