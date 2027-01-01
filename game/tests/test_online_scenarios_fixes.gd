extends "res://tests/test_online_scenarios.gd"
## A finale still owed, the pause card over a closing turn, a turn refused for now, the review card
## during the chat check and the worn ability of a room that was left.
const UnsentTurns = preload("res://services/unsent_turns.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const AbilityEquip = preload("res://services/ability_equip.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")

## The fields _probe_chat_room reads, counting whole-room copies.
const FriendRoster = preload("res://services/friend_roster.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

class Probed extends RefCounted:
	var copies := 0
	func chat_probe_due() -> bool: return false
	func probe_chat_room() -> bool: return false
	func chat_room() -> bool: return false
	func snapshot() -> Dictionary:
		copies += 1
		return {"guest_id": "x"}

func scenarios() -> Array[Callable]:
	return [_friends_list_after_the_card, _firewall_page, _owed_finale_from_the_list, _too_many_requests, _review_during_the_chat_check, _ability_kept_by_a_left_room]

func suite_name() -> String:
	return "Online scenarios (fixes)"

func _owed_finale_from_the_list() -> void:
	await _begin("finale owed, opened from Your rooms")
	var room: String = await h.hosted_and_joined()
	for turn in 8:
		if h.server.accepted(room).size() >= 5: break
		var device: Node = host if h.server.active_player(room) == host.player_id else guest
		await h.step(device.label + " takes a turn", func():
			h.nudge(device)
			await h.settle()
			await h.continue_after_turn(device)
			await h.take_turn(device))
	var closer: Node = host if h.server.active_player(room) == host.player_id else guest
	var watcher: Node = guest if closer == host else host
	# The harness chapter ships no scene, and only a level with one plays its closing turn back.
	_give_ending(watcher)
	await h.step("closer notices", func(): h.nudge(closer))
	await h.step("closer continues", func(): await h.continue_after_turn(closer))
	await h.step("closer takes the closing turn", func(): await h.take_turn(closer))
	h.check(h.server.room_state(room) == "complete", "the room is finished")
	await h.step("the other player's room hears of it", func():
		await h.continue_after_turn(watcher)
		h.nudge(watcher))
	var child: Node = watcher.child()
	h.check(child != null and child.mode == "watch", "the closing turn plays (%s)" % watcher.where())
	h.back(watcher)
	await h.frames(3)
	h.check(child.mode == "paused" and watcher.button("retry") == null, "the pause over a closing turn has no Try again (%s)" % child.mode)
	await h.step("they go home", func(): child._leave(), [watcher])
	await h.step("they open the hub", func(): h.open_hub(watcher))
	await h.step("finished rooms", func(): h.press(watcher, "Completed"))
	await h.step("they tap the room", func():
		h.open_room_card(watcher, room)
		# The room screen comes after its read: the scene goes on as it appears, before the card is drawn.
		for frame in 600:
			if watcher.child() != null: break
			await h.frames(1)
		_give_ending(watcher))
	child = watcher.child()
	h.check(h.current_room(watcher) == room and child != null and child.mode == "watch", "the room opens on the closing turn again (%s)" % watcher.where())
	if child != null:
		h.check(child.ending_flow.owed(), "its finale is owed")
		child._finale_over(false)
		child.ending_flow.owe_turn(false)
		await h.step("they leave after the finale", func(): child._leave(), [watcher])
	await h.step("they open the hub again", func(): h.open_hub(watcher))
	await h.step("finished rooms again", func(): h.press(watcher, "Completed"))
	await h.step("they tap it again", func(): h.open_room_card(watcher, room))
	h.check(h.current_room(watcher) != room, "a finale that has played leaves the room to its replay (%s)" % watcher.where())

## A room card drawn while the friends list was still being read for the first time gets Add friend when it lands.
func _friends_list_after_the_card() -> void:
	await _begin("friends list lands after the room card")
	var room: String = await h.hosted_and_joined()
	var unread: RefCounted = FriendRoster.new("user://harness-unread-roster-%d.json" % Time.get_ticks_usec())
	FriendRoster.use_shared(unread)
	host.app.partner_friends.roster = unread
	host.app.friends_client = null
	host.api.faults.append({"path": "/v1/friends", "kind": "hold", "count": 1})
	var child: Node = host.child()
	# A narrow screen: its centred card is the one that carries Add friend (the wide panel has no such row).
	child.ui.set_anchors_preset(Control.PRESET_TOP_LEFT)
	child.ui.size = Vector2(800, 720)
	child._show_ready()
	await h.frames(3)
	h.check(child.online_session.last_room() == room and _add_friend(child) == null, "no Add friend while the list is out")
	for frame in 60:
		if host.api.held > 0: break
		await h.frames(1)
	host.api.release_held()
	for frame in 300:
		if _add_friend(child) != null: break
		await h.frames(1)
	h.check(_add_friend(child) != null, "the card gets Add friend when the list lands (%s)" % host.where())
	await h.step("they go home", func(): child._leave(), [host])
	await h.step("they open the hub", func(): h.open_hub(host))
	h.check(host.hub() != null and host.app.partner_friends.arrived.is_connected(host.hub().friends_arrived), "Your rooms listens for the list too")
	FriendRoster.use_shared(null)

## The card's Add friend, whose words are the button's own or a label on it.
func _add_friend(child: Node) -> Control:
	for node: Node in child.find_children("*", "Control", true, false):
		if (node is Button or node is Label) and node.text == PlayerCopy.ROOM_ADD_FRIEND and node.is_visible_in_tree() and not node.is_queued_for_deletion(): return node
	return null

## A firewall's or proxy's own 4xx page carries none of the server's codes (here an answer with an empty code): it
## is no refusal, so the turn waits and goes again by itself.
func _firewall_page() -> void:
	await _begin("turn met by a firewall page")
	await h.step("host opens the hub", func(): h.open_hub(host))
	await h.step("host hosts", func(): h.host_room(host))
	var room: String = h.current_room(host)
	h.check(not room.is_empty(), "a new room is hosted (at %s)" % host.where())
	var path := "/v2/rooms/" + room + "/turns"
	await h.step("the turn meets the page", func():
		host.api.faults.append({"path": path, "kind": "status", "status": 403, "code": "", "count": 1})
		await h.take_turn(host), [host])
	var waiting: Dictionary = host.child().journey.pending()
	h.check(not waiting.is_empty() and not waiting.held, "the turn waits, it is not refused (%s)" % str(waiting.get("error_code", "")))
	h.check(h.server.accepted(room).is_empty(), "the server never saw it")
	await h.step("time passes", func(): h.elapse(host, 6000))
	h.check(h.server.accepted(room).size() == 1 and host.child().journey.pending().is_empty(), "it is sent again by itself within seconds (%d)" % h.server.accepted(room).size())

## Any scene will do: it is offered, and the test ends it before it plays.
func _give_ending(device: Node) -> void:
	var child: Node = device.child()
	if child == null: return
	child.chapter = child.chapter.duplicate()
	child.chapter.ending = "bath_day"

func _too_many_requests() -> void:
	await _begin("429 on a background send")
	await h.step("host opens the hub", func(): h.open_hub(host))
	await h.step("host hosts", func(): h.host_room(host))
	var room: String = h.current_room(host)
	var busy := {"path": "/v2/rooms/" + room + "/turns", "kind": "status", "status": 429, "code": "rate_limited", "headers": ["Retry-After: 60"], "count": 99}
	await h.step("the turn is refused for now", func():
		host.api.faults.append(busy.duplicate())
		await h.take_turn(host), [host])
	await h.step("host leaves the room", func():
		host.api.faults.append(busy.duplicate())
		h.back(host), [host])
	h.check(host.hub() != null and h.server.accepted(room).is_empty(), "on Your rooms with the turn unsent (%s)" % host.where())
	host.api.faults.clear()
	var wake: Variant = host.app.relay_session.unsent().get("wake")
	h.check(wake is SceneTreeTimer, "the wait has a wake-up of its own")
	if wake is SceneTreeTimer:
		UnsentTurns.test_ahead_ms += 61000
		wake.time_left = 0.0
		await h.frames(30)
	h.check(h.server.accepted(room).size() == 1, "the turn goes by itself once the wait is over")

func _review_during_the_chat_check() -> void:
	await _begin("review card during the chat check")
	var room: String = await h.hosted_and_joined()
	await h.step("host notices", func(): h.nudge(host))
	var child: Node = host.child()
	await h.step("host starts a turn", func(): await h.play_turn(host, 0.5))
	# The check goes out while the turn still plays, so it is out as the turn ends.
	host.api.faults.append({"path": "/v2/rooms/" + room, "kind": "hold"})
	# Only now: the session's capability reads say what the harness server offers.
	RoomsApi.chat_supported = true
	child.journey._chat_room = false
	child.journey._chat_probes = 0
	child.journey._chat_probe_at = 0
	child._probe_chat_room()
	await h.frames(2)
	h.check(host.api.held == 1, "the chat check is out")
	await h.finish_turn(host)
	await h.frames(20)
	h.check(host.api.held == 1, "the chat check is still out as the turn ends")
	h.check(not child.journey.draft().is_empty(), "the ended turn is kept (%s)" % child.journey.last_error)
	h.check(child.mode == "review" and host.button("save") == null, "Save turn waits for it (%s)" % child.mode)
	for frame in 60:
		if host.api.held > 0: break
		await h.frames(1)
	host.api.release_held()
	await h.frames(20)
	h.check(host.button("save") != null, "Save turn wakes when the check ends")
	var probed := Probed.new()
	var journey: RefCounted = child.journey
	child.journey = probed
	child._probe_chat_room()
	child.journey = journey
	h.check(probed.copies == 0, "no whole-room copy when no check is due (%d)" % probed.copies)
	RoomsApi.chat_supported = false

func _ability_kept_by_a_left_room() -> void:
	await _begin("worn ability of a room left mid-stage")
	var worn := [AbilityCatalog.YOYO]
	AbilityEquip.use_source(func() -> Dictionary: return {"id": worn[0], "level": 1})
	var room: String = await h.hosted_and_joined()
	await h.step("host notices", func(): h.nudge(host))
	await h.step("host starts a turn", func(): await h.play_turn(host, 0.5))
	h.check(host.child().ability_turn._level_ability().get("id") == worn[0], "the room starts with the worn ability")
	await h.step("host leaves with a draft", func():
		h.back(host)
		host.child()._leave(), [host])
	worn[0] = AbilityCatalog.SWAP
	await h.step("host opens the hub", func(): h.open_hub(host))
	await h.step("host reopens", func(): h.open_room_card(host, room))
	h.check(host.child() != null and host.child().ability_turn._level_ability().get("id") == AbilityCatalog.YOYO, "a draft keeps the ability")
	await h.step("host finishes and saves", func():
		h.press(host, "resume")
		await h.finish_turn(host)
		h.save_turn(host))
	await h.step("host leaves", func(): host.child()._leave(), [host])
	await h.step("host opens the hub", func(): h.open_hub(host))
	await h.step("host reopens", func(): h.open_room_card(host, room))
	# The friend's turn now: the card has no simulation to ask, so the rule and what the level keeps are read.
	var turn: RefCounted = host.child().ability_turn if host.child() != null else null
	h.check(turn != null and not turn._level_unbegun() and AbilityEquip.in_level(turn._ability_level_key()).get("id") == AbilityCatalog.YOYO, "an accepted turn keeps the ability")
	AbilityEquip.use_source(Callable())
