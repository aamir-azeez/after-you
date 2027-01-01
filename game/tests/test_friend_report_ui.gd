extends SceneTree
## Report on a friend's profile (presentation/friends_flow.gd can_report_friend, the shared report_popup.gd):
## - it shows only for an accepted friend while the server sends `friend_report_version` 1;
## - the pop-up opens on the reasons, a reason and Send report send client.report_friend and a toast says it was received;
## - a refused send (no longer friends) says so and leaves Report usable: nothing stays saved, so it can go again;
## - on a friend's overview opened by the flow, a tap on Report opens the reasons over it (the overview waits hidden and
##   stays up behind it and takes Back), and a tap on Block asks first, then blocks and closes the overview.
const Client = preload("res://services/safety_client.gd")
const Store = preload("res://services/safety_store.gd")
const ReportPopup = preload("res://presentation/report_popup.gd")
const FriendsFlow = preload("res://presentation/friends_flow.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const ProfileClient = preload("res://services/profile_client.gd")
const Registry = preload("res://services/chapter_registry.gd")
const DisplayNames = preload("res://services/display_names.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const HiddenNames = preload("res://services/hidden_names.gd")
const OWNER := "HHHHHHHHHHHHHHHHHHHHHH"
const PEER := "GGGGGGGGGGGGGGGGGGGGGG"
const FriendRoster = preload("res://services/friend_roster.gd")
const PartnerFriends = preload("res://services/partner_friends.gd")
const FriendsClient = preload("res://services/friends_client.gd")
const PeopleStrip = preload("res://presentation/kit/people_strip.gd")
const DuelsFlow = preload("res://presentation/duels/duels_flow.gd")

## The duel result page as duels_flow.gd wires its people strip.
class DuelPage extends RefCounted:
	var people_on := false
	var people_state: Callable
	var person_add: Callable
	var person_view: Callable
	var view := {}

class FlowHost extends Node:
	var relay_session: RefCounted
	var application_backgrounded := false
	var toasts: Array = []
	func _toast(line: String) -> void:
		toasts.append(line)
	func _init(session: RefCounted) -> void:
		relay_session = session

## Main as the flow reads it to open a friend's overview and its Report and Block (friends_flow.gd host contract).
class OverviewHost extends FlowHost:
	var api: Node
	var partner_friends: RefCounted
	var friends_flow: Node
	var saves := {"data": {"settings": {}}}
	var friend_nicknames := Nicknames.new()
	var notification_flow := Notices.new()
	func _relay_identity() -> Dictionary:
		return {"ready": true, "player_id": OWNER, "epoch": 1}
	func _paid_content_hidden() -> bool:
		return false
	func _friends_client(_make: bool) -> RefCounted:
		return null

## Friends as the flow opens a page over it.
class FriendsStub extends CanvasLayer:
	func _init() -> void:
		layer = 50  # friends_screen.gd's own layer
	func open_overlay(page: CanvasLayer) -> void:
		add_child(page)

## The friends list as the flow reads it, and the real name resolver (a friend's overview names and id).
class ListClient extends RefCounted:
	var rows: Array = []
	## False: nothing read since the app started.
	var read := true
	func view() -> Dictionary:
		return {"friends": rows} if read else {}

class RealNicknames extends Nicknames:
	var real: RefCounted
	func display_name(base: String, me: String, friend: String, given: String) -> String:
		return real.display_name(base, me, friend, given)

class IdentityHost extends OverviewHost:
	var list := ListClient.new()
	func _init(session: RefCounted) -> void:
		super(session)
		var real := RealNicknames.new()
		real.real = FriendNicknames.new("user://friend-report-ui-nicknames-" + str(Time.get_ticks_usec()) + ".json")
		friend_nicknames = real
	func _friends_client(_make: bool) -> RefCounted:
		return list

class Nicknames extends RefCounted:
	func display_name(_base: String, _me: String, _friend: String, given: String) -> String:
		return given

## The friends read of a phone that never made one: each read waits until the test answers it.
class Reads extends RefCounted:
	signal answered(reply: Dictionary)
	var count := 0
	func send(_method: int, _path: String, _body: Dictionary) -> Dictionary:
		count += 1
		return await answered

class Notices extends Node:
	var lines: Array = []
	func friends_poll_failed(_text: String) -> void: pass
	func friends_notice(text: String, _news: bool) -> void:
		lines.append(text)

## The app's request queue as the safety and profile clients call it: the same answers as _transport.
class Api extends Node:
	var base_url := "https://example.test"
	var player_id := OWNER
	var device_token := "test-credential"
	var answer: Callable
	func request_json(method: int, path: String, body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		return await answer.call(method, path, body)

var checks := 0
var failures := 0
var refuse := false
var nameless := false
var posts: Array = []
var toasts: Array = []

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
	elif path == "/v1/safety/blocks/" + PEER:
		posts.append({"blocked": PEER})
		data = {"schema_version": 1, "blocked": true, "player_id": PEER}
	elif path == "/v1/profile/" + PEER:
		data = {"schema_version": 1, "own": false, "display_name": null if nameless else "Pebble", "username": null, "level": 3, "time_ticks": 30 * 600, "duels": 2, "win_percent": 50,
			"full_journey_since": null, "best": {}, "favourite_level": null, "outfit": {"h": "0a1b2c3d", "ids": {}}, "record": null}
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

## A list never read is read once when something first needs it, again only after a failed read's wait, and what was
## drawn without Add friend gets it when the list arrives; a friend is never offered it.
func _list_never_read(host: OverviewHost, flow: Node, over: Node) -> void:
	# The reads below hand their names to a store of their own.
	var names_store: RefCounted = DisplayNames.shared()
	DisplayNames.use_shared(DisplayNames.new("user://friend-report-ui-unread-names-%d.json" % Time.get_ticks_usec()))
	for status: String in ["", "accepted"]:
		var roster: RefCounted = FriendRoster.new("user://friend-report-ui-unread-%s-%d.json" % [status, Time.get_ticks_usec()])
		FriendRoster.use_shared(roster)
		var reads := Reads.new()
		var client := FriendsClient.new(host.api, host._relay_identity, reads.send)
		var now := [1000]
		client.clock_ms = func() -> int: return now[0]
		var partner := PartnerFriends.new(func() -> Dictionary: return {"server": host.api.base_url, "owner": OWNER}, func(_make: bool) -> RefCounted: return client, roster)
		host.partner_friends = partner
		_check(partner.state(PEER) == PartnerFriends.HIDDEN and reads.count == 1, "A room screen asks for the list (%d reads)" % reads.count)
		_check(partner.state(PEER) == PartnerFriends.HIDDEN and not flow.link_known() and reads.count == 1, "One read is out at a time")
		reads.answered.emit({"ok": false, "status": 0, "code": "connection_interrupted"})
		await process_frame
		_check(partner.state(PEER) == PartnerFriends.HIDDEN and reads.count == 1, "A failed read is left alone")
		now[0] += FriendsClient.REFRESH_MS + 1
		var page: CanvasLayer = flow.show_profile_over(over, PEER, 70, PEER)
		_check(reads.count == 2 and not page.add_friend.is_valid(), "and asked for again later, by whichever screen needs it")
		host.friends_flow = flow
		var duels := DuelsFlow.new(host)
		var duel_page := DuelPage.new()
		duels._wire_people(duel_page)
		var person := {"id": PEER, "side": 1, "slot": 0, "name": "Pebble", "caption": "", "look": {}}
		person.merge(duel_page.people_state.call(person), true)
		var strip: Control = PeopleStrip.build([person], func(_who: Dictionary) -> bool: return true, func(_who: Dictionary) -> void: pass)
		over.add_child(strip)
		_check(strip.find_child("PeopleAdd", true, false) == null, "Nothing is offered while the list is out")
		var friends: Array = [] if status.is_empty() else [{"player_id": PEER, "request_id": "RRRRRRRRRRRRRRRRRRRRRR", "status": status, "online": false, "join_available": false, "expires_after_seconds": 0}]
		reads.answered.emit({"ok": true, "status": 200, "data": {"schema_version": 1, "friend_code": OWNER, "friends": friends, "shared_room": null, "refresh_after_seconds": 60}})
		await process_frame
		await process_frame
		var button: Button = strip.find_child("PeopleAdd", true, false)
		var wanted := PlayerCopy.PEOPLE_ADD if status.is_empty() else PlayerCopy.PEOPLE_FRIENDS
		_check(button != null and button.text == wanted, "The strip gets %s when it arrives" % wanted)
		_check(page.add_friend.is_valid() and page.is_friend == (status == "accepted"), "So does the open overview (%s)" % status)
		_check(partner.state(PEER) == (PartnerFriends.ADDABLE if status.is_empty() else PartnerFriends.HIDDEN) and reads.count == 2, "And the room screens, with no more reads (%d)" % reads.count)
		strip.free()
		page.free()
		duels.free()
	DisplayNames.use_shared(names_store)

func _settle(_screen: Node) -> void:
	for _i in 20:
		await process_frame

func _toast(line: String) -> void:
	toasts.append(line)

## The pop-up for `target` over the root, and the reason picked and sent as a player does: toggle, then Send report.
func _popup(target: Dictionary) -> CanvasLayer:
	var popup: CanvasLayer = ReportPopup.open(root, target, _toast)
	await _settle(popup)
	return popup

func _send(popup: CanvasLayer, code: String) -> void:
	(popup.find_child("Reason_" + code, true, false) as Button).button_pressed = true
	popup.send_button.pressed.emit()
	await _settle(popup)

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
	# Success: the reasons first, a reason and Send report send the friend report, and a toast says it was received.
	var popup := await _popup({"name": "Pebble", "client": client, "friend": PEER})
	_check(popup.find_child("Reason_harassment", true, false) != null and _text(popup).contains("Report Pebble?"), "It opens on the reasons, titled with the name")
	await _send(popup, "harassment")
	_check(posts.size() == 1 and posts[0].room_family == "friend" and posts[0].room_id == PEER and posts[0].reason == "harassment", "The reason goes as a friend report")
	_check(toasts[-1] == PlayerCopy.SAFETY_SCREEN_258F2B933FD3 and client.pending_report().is_empty() and not is_instance_valid(popup), "It says the report was received, and the pop-up is gone")
	# Failure: no recent match says so, nothing stays saved, and Report can be used again.
	refuse = true
	popup = await _popup({"name": "Pebble", "client": client, "friend": PEER})
	await _send(popup, "other")
	_check(toasts[-1] == PlayerCopy.PROFILE_REPORT_NEEDS_MATCH and client.pending_report().is_empty(), "No recent match is said, and nothing stays saved")
	refuse = false
	popup = await _popup({"name": "Pebble", "client": client, "friend": PEER})
	await _send(popup, "hate")
	_check(posts.size() == 3 and toasts[-1] == PlayerCopy.SAFETY_SCREEN_258F2B933FD3, "Report goes again after a refused send")
	# By seat: the same card and lines, the seat form goes out, and a refusal says the same thing.
	popup = await _popup({"name": "", "client": client, "seat": {"board": "relay-isles@3", "duel_id": "ab12".repeat(8), "seat": 1}})
	_check(_text(popup).contains(PlayerCopy.REPORT_POPUP_UNNAMED), "An unnamed stranger is titled Report this player?")
	await _send(popup, "harassment")
	_check(posts[-1].room_family == "duel" and posts[-1].duel.seat == 1 and not str(posts[-1]).contains(PEER) and toasts[-1] == PlayerCopy.SAFETY_SCREEN_258F2B933FD3, "The seat goes as a duel report with no player id, and it says received")
	await _overview()
	await _entry_points()
	await _nicknamed()
	await _identity_everywhere()
	print("Friend report ui: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A friend's overview as the flow opens it from Friends: Report and Block are tapped as the player taps them.
func _overview() -> void:
	var session: RefCounted = load("res://services/relay_online_session.gd").new(null, func() -> Dictionary: return {}, RefCounted.new())
	session.capabilities = {"profiles_version": 1.0, "friend_report_version": 1.0}
	var host := OverviewHost.new(session)
	host.api = Api.new()
	host.api.answer = _transport
	root.add_child(host)
	host.add_child(host.api)
	host.add_child(host.notification_flow)
	var flow := FriendsFlow.new(host)
	host.add_child(flow)
	flow.screen = FriendsStub.new()
	host.add_child(flow.screen)
	var row := {"player_id": PEER, "request_id": "RRRRRRRRRRRRRRRRRRRRRR", "status": "accepted", "username": null}
	flow.open_profile(PEER, false, row)
	var page: CanvasLayer = flow._profile_page
	_check(page != null and page.get_parent() == flow.screen, "The flow opens the friend's overview")
	if page == null: return
	for _i in 120:
		if page.state() == "ready": break
		await process_frame
	await _settle(page)
	var report: Button = page.find_child("ProfileReport", true, false)
	var block: Button = page.find_child("ProfileBlock", true, false)
	_check(report != null and block != null, "The overview has Report and Block")
	if report == null or block == null: return
	# Report: the pop-up opens over the overview, which stays up behind it; its X closes it without sending.
	report.pressed.emit()
	var popup: CanvasLayer = flow._safety_page
	_check(is_instance_valid(popup) and popup.is_inside_tree() and page.visible, "Report opens the pop-up over the overview")
	if not is_instance_valid(popup): return
	await _settle(popup)
	_check(popup.find_child("Reason_harassment", true, false) != null and _text(popup).contains("Report Pebble?"), "It opens on the reasons, titled with the name")
	report.pressed.emit()
	_check(flow._safety_page == popup, "A second tap opens no second pop-up")
	var sent := posts.size()
	(popup.modal.find_child("ModalClose", true, false) as Button).pressed.emit()
	await _settle(page)
	_check(not is_instance_valid(popup) and page.visible and posts.size() == sent, "X closes it without sending, and the overview is still there")
	# Report again from the same overview, then a reason and Send report send it and say so.
	report.pressed.emit()
	popup = flow._safety_page
	await _settle(popup)
	await _send(popup, "hate")
	_check(posts.size() == sent + 1 and posts[-1].room_id == PEER and host.toasts[-1] == PlayerCopy.SAFETY_SCREEN_258F2B933FD3 and page.visible, "A second Report sends and says it was received")
	block.pressed.emit()
	await _settle(page)
	var modal: Control = page.find_child("BlockPopupCard", true, false)
	_check(modal != null and not posts.has({"blocked": PEER}), "Block asks first")
	if modal == null: return
	_button(modal, PlayerCopy.PROFILE_BLOCK).pressed.emit()
	for _i in 30:
		if not is_instance_valid(page): break
		await process_frame
	_check(posts.has({"blocked": PEER}) and not is_instance_valid(page) and host.notification_flow.lines.has(PlayerCopy.PROFILE_BLOCKED), "Block sends, the overview closes and says so")
	host.queue_free()
	await process_frame

## A bad name report on a friend this player nicknamed hides the name the friend goes by, never the nickname: from
## their overview, and from a screen that only has the words on it (a room, a replay, a typed message).
func _nicknamed() -> void:
	HiddenNames.reset("user://friend-report-ui-hidden-" + str(Time.get_ticks_usec()) + ".json")
	var session: RefCounted = load("res://services/relay_online_session.gd").new(null, func() -> Dictionary: return {}, RefCounted.new())
	session.capabilities = {"profiles_version": 1.0, "friend_report_version": 1.0}
	var host := IdentityHost.new(session)
	host.api = Api.new()
	host.api.answer = _transport
	root.add_child(host)
	host.add_child(host.api)
	host.add_child(host.notification_flow)
	var flow := FriendsFlow.new(host)
	host.add_child(flow)
	flow.screen = FriendsStub.new()
	host.add_child(flow.screen)
	var row := {"player_id": PEER, "request_id": "RRRRRRRRRRRRRRRRRRRRRR", "status": "accepted", "username": null}
	host.list.rows = [row]
	(host.friend_nicknames as RealNicknames).real.set_nickname(host.api.base_url, OWNER, PEER, "Sunny")
	flow.open_profile(PEER, false, row)
	var page: CanvasLayer = flow._profile_page
	for _i in 120:
		if page.state() == "ready": break
		await process_frame
	(page.find_child("ProfileReport", true, false) as Button).pressed.emit()
	var popup: CanvasLayer = flow._safety_page
	await _settle(popup)
	_check(_text(popup).contains("Report Sunny?"), "The pop-up names them as this phone does")
	await _send(popup, "bad_name")
	_check(HiddenNames.has("Pebble") and not HiddenNames.has("Sunny"), "Their own name is hidden, not the nickname")
	page.close()
	host.queue_free()
	await process_frame
	# Only the words on screen: the friend behind the nickname is found on this phone.
	HiddenNames.clear()
	var saved := FriendNicknames.new()
	saved.set_nickname("https://example.test", OWNER, PEER, "Sunny")
	DisplayNames.shared().take_friends_page("https://example.test", OWNER, {"display_name": null, "friends": [{"player_id": PEER, "display_name": "Pebble"}]})
	await ReportPopup._deliver({"name": "Sunny", "send": func(_reason: String) -> bool: return true}, "bad_name", Callable())
	_check(HiddenNames.has("Pebble") and not HiddenNames.has("Sunny"), "A report by the words on screen hides their own name too")
	saved.clear_owner(OWNER)
	HiddenNames.clear()
	HiddenNames.reset()

## Report from every place the overview opens (Friends, a duel result or room hub through show_profile_over, a stranger
## by seat): the reasons page is visible, in the overview's parent and above its layer (so it owns the taps, not the
## screen under it), Cancel brings the overview back, a reason sends and says so, and the overview never closes.
func _entry_points() -> void:
	var session: RefCounted = load("res://services/relay_online_session.gd").new(null, func() -> Dictionary: return {}, RefCounted.new())
	session.capabilities = {"profiles_version": 1.0, "friend_report_version": 1.0, "seat_report_version": 1.0}
	var host := OverviewHost.new(session)
	host.api = Api.new()
	host.api.answer = _transport
	root.add_child(host)
	host.add_child(host.api)
	host.add_child(host.notification_flow)
	var flow := FriendsFlow.new(host)
	host.add_child(flow)
	flow.screen = FriendsStub.new()
	host.add_child(flow.screen)
	var row := {"player_id": PEER, "request_id": "RRRRRRRRRRRRRRRRRRRRRR", "status": "accepted", "username": null}
	var result_screen := CanvasLayer.new()
	result_screen.layer = 50
	host.add_child(result_screen)
	var seat := {"board": "relay-isles@3", "duel_id": "ab12".repeat(8), "seat": 1}
	var cases := [
		["Friends list", func() -> CanvasLayer:
			flow.open_profile(PEER, false, row)
			return flow._profile_page],
		["duel or room by id", func() -> CanvasLayer: return flow.show_profile_over(result_screen, PEER, 70, PEER)],
		["duel stranger by seat", func() -> CanvasLayer: return flow.show_profile_over(result_screen, PEER, 70, "", seat)],
	]
	for entry: Array in cases:
		var label: String = entry[0]
		var page: CanvasLayer = entry[1].call()
		_check(page != null, "%s: the overview opens" % label)
		if page == null: continue
		for _i in 120:
			if page.state() == "ready": break
			await process_frame
		var report: Button = page.find_child("ProfileReport", true, false)
		_check(report != null, "%s: the overview has Report" % label)
		if report == null: continue
		var sent := posts.size()
		report.pressed.emit()
		var popup: CanvasLayer = flow._safety_page
		_check(is_instance_valid(popup) and popup.is_inside_tree() and popup.get_parent() == page, "%s: the pop-up is up over the overview" % label)
		if not is_instance_valid(popup): continue
		await _settle(popup)
		_check(popup.layer > page.layer and popup.modal.get_viewport_rect().size.y >= popup.modal.find_child("ModalPanel", true, false).size.y and popup.find_child("Reason_harassment", true, false) != null, "%s: it draws above the overview and fits the screen" % label)
		popup.modal.go_back()
		await _settle(page)
		_check(page.visible and (not is_instance_valid(flow._safety_page) or flow._safety_page.is_queued_for_deletion()) and posts.size() == sent, "%s: Back closes it without sending" % label)
		report.pressed.emit()
		popup = flow._safety_page
		await _settle(popup)
		await _send(popup, "hate")
		_check(posts.size() == sent + 1 and host.toasts[-1] == PlayerCopy.SAFETY_SCREEN_258F2B933FD3, "%s: a reason sends and says it was received" % label)
		_check(page.visible and is_instance_valid(page) and not page.is_queued_for_deletion(), "%s: the overview is still there" % label)
		page.close()
		await process_frame
	# A room's own Report (the hub, a room panel) opens under a screen on layer 50: it still draws and takes taps above it.
	var under := CanvasLayer.new()
	under.layer = 50
	root.add_child(under)
	var room_popup: CanvasLayer = ReportPopup.open(under, {"name": "", "client": Client.new(null, _identity, Store.new("user://friend-report-ui-room-" + str(Time.get_ticks_usec())), _transport), "room": {"room_family": "relay", "room_id": "RRRRRRRRRRRRRRRRRRRRRR", "peer_id": PEER, "photos": []}}, _toast)
	await _settle(room_popup)
	_check(room_popup.layer > under.layer and room_popup.find_child("Reason_harassment", true, false) != null, "A room's Report opens on the reasons, above the screen it was opened from")
	under.queue_free()
	host.queue_free()
	await process_frame

## Whoever opens a player's overview sees the same name, and only a friend's shows the friend id: a player the server
## gave no name reads as their generated name from a Friends row and from a board or room alike, a friend's id shows
## from every opener, a stranger's never does.
func _identity_everywhere() -> void:
	nameless = true
	var session: RefCounted = load("res://services/relay_online_session.gd").new(null, func() -> Dictionary: return {}, RefCounted.new())
	session.capabilities = {"profiles_version": 1.0, "friend_report_version": 1.0}
	var host := IdentityHost.new(session)
	host.api = Api.new()
	host.api.answer = _transport
	root.add_child(host)
	host.add_child(host.api)
	host.add_child(host.notification_flow)
	var store := DisplayNames.new("user://friend-report-ui-names-" + str(Time.get_ticks_usec()) + ".json")
	DisplayNames.use_shared(store)
	store.set_enabled(host.api.base_url, OWNER, true)
	var generated := DisplayNames.anonymous_name(PEER)
	_check(not generated.is_empty(), "The test player has a generated name")
	var flow := FriendsFlow.new(host)
	host.add_child(flow)
	flow.screen = FriendsStub.new()
	host.add_child(flow.screen)
	var over := CanvasLayer.new()
	host.add_child(over)
	var row := {"player_id": PEER, "request_id": "RRRRRRRRRRRRRRRRRRRRRR", "status": "accepted", "username": null}
	# A request sent here reads Request sent only while the friends list still has it out.
	flow._asked_refs[PEER] = true
	var asked_row := {"player_id": PEER, "request_id": "RRRRRRRRRRRRRRRRRRRRRR", "status": "outgoing", "username": null}
	for listed: Array in [[[asked_row], true], [[], false], [[asked_row.merged({"status": "incoming"}, true)], false]]:
		host.list.rows = listed[0]
		var asked_page: CanvasLayer = flow.show_profile_over(over, PEER, 70, PEER)
		_check(asked_page.request_sent == listed[1], "A request that is %s the list: Request sent is %s" % ["out on" if listed[1] else "gone from", listed[1]])
		await _settle(asked_page)
		asked_page.free()
	_check(flow.request_out("", true) and not flow.request_out("", false), "With no id, what this session sent decides")
	# After a restart no list is read yet: the roster this phone kept says who is a friend, with no read.
	var kept_roster: RefCounted = FriendRoster.new("user://friend-report-ui-roster-" + str(Time.get_ticks_usec()) + ".json")
	FriendRoster.use_shared(kept_roster)
	host.list.read = false
	host.partner_friends = PartnerFriends.new(func() -> Dictionary: return {"server": host.api.base_url, "owner": OWNER}, func(_make: bool) -> RefCounted: return null, kept_roster)
	_check(not flow.link_known() and not flow.is_friend(PEER), "Never read: nothing is known about them")
	var unknown_page: CanvasLayer = flow.show_profile_over(over, PEER, 70, PEER)
	_check(not unknown_page.add_friend.is_valid(), "And no Add friend is offered")
	unknown_page.free()
	kept_roster.take_page(host.api.base_url, OWNER, {"friends": [row]})
	_check(flow.link_known() and flow.is_friend(PEER), "A friend of long standing stays one after a restart")
	var friend_page: CanvasLayer = flow.show_profile_over(over, PEER, 70, PEER)
	_check(friend_page.is_friend, "Their overview says Friends")
	friend_page.free()
	await _list_never_read(host, flow, over)
	host.list.read = true
	FriendRoster.use_shared(null)
	flow._asked_refs.clear()
	var names: Array[String] = []
	for friends: bool in [false, true]:
		host.list.rows = [row] if friends else []
		var cases := [
			["Friends row", func() -> CanvasLayer:
				flow.open_profile(PEER, false, row if friends else {"player_id": PEER, "status": "none"})
				return flow._profile_page],
			["board or room", func() -> CanvasLayer: return flow.show_profile_over(over, PEER, 70, PEER)],
		]
		for entry: Array in cases:
			var label: String = "%s (%s)" % [entry[0], "friend" if friends else "not a friend"]
			var page: CanvasLayer = entry[1].call()
			_check(page != null, "%s: opens" % label)
			if page == null: continue
			for _i in 120:
				if page.state() == "ready": break
				await process_frame
			await _settle(page)
			var shown := (page.find_child("ProfileName", true, false) as Label).text
			names.append(shown)
			_check(shown == generated, "%s: the nameless player shows the generated name (%s)" % [label, shown])
			var tag: Button = page.find_child("ProfileId", true, false)
			if friends: _check(tag != null and page.is_friend and tag.text.contains(PEER), "%s: the friend id shows" % label)
			else: _check(tag == null and not page.is_friend, "%s: a stranger's id stays hidden" % label)
			page.close()
			await process_frame
			await process_frame
	_check(names.size() == 4 and names.all(func(n: String) -> bool: return n == names[0]), "One player reads the same name from every opener")
	DisplayNames.use_shared(null)
	host.queue_free()
	await process_frame
	nameless = false
