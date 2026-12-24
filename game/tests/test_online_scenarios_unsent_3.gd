extends "res://tests/test_online_scenarios_unsent.gd"
## A turn that hangs holds nothing but its own room, and one the friend's join
## turned back goes to the friend without its room being opened.
const ShareCodes = preload("res://services/share_codes.gd")
const HANGS := {"kind": "hold"}

func scenarios() -> Array[Callable]:
	return [_one_hangs_in_the_list, _one_hangs_then_a_solo_level, _one_hangs_then_an_invite_link, _joined_with_another_room_open, _joined_and_closed_at_each_step, _joined_while_the_room_was_open, _joined_while_it_was_on_its_way, _joined_then_opened_at_once]

func suite_name() -> String:
	return "Online scenarios (unsent turns, one hangs or the friend joined)"

func _took(room: String) -> bool:
	return h.server.accepted(room).size() == 1

## One room's turn hangs: the next one in the list and the one played meanwhile both arrive.
func _one_hangs_in_the_list() -> void:
	await _begin("one turn hangs in the list")
	await h.step("host opens the hub", func(): h.open_hub(host))
	var slow := await _host_with_turn(OUTAGE)
	var quick := await _host_with_turn(OUTAGE, {slow: OUTAGE})
	UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MS * 4
	await h.step("the list sends both, and the first hangs", func():
		_fail_turns(host, slow, HANGS)
		h.nudge(host)
		await _until(func() -> bool: return host.api.held == 1)
		UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MS
		await _until(_took.bind(quick))
		h.check(_took(quick) and host.api.held == 1, "the other room's turn arrives beside it")
		await _until(func() -> bool: return not _says_unsent(host, quick))
		h.check(not _says_unsent(host, quick) and _says_unsent(host, slow), "each card says its own")
		h.host_room(host)
		await _until(func() -> bool: return h.current_room(host) not in ["", slow, quick] and host.child().mode == "ready")
		var third: String = h.current_room(host)
		h.check(await h.play_turn(host) and h.save_turn(host), "a turn is played in a third room (at %s)" % host.where())
		await _until(_took.bind(third))
		h.check(_took(third) and host.api.held == 1, "the third room's turn arrives while the first still hangs")
		host.api.release_held(), [host])
	h.check(_took(slow) and _posts(host, slow) == 3, "the slow turn arrives with the one request it went out in (%d)" % _posts(host, slow))
	await h.finish()

## Hosts a room, saves its turn on a line that hangs, goes Home and does `then` meanwhile.
func _hang_and_go_home(then: Callable) -> String:
	await h.step("host opens the hub", func(): h.open_hub(host))
	await h.step("host hosts", func(): h.host_room(host))
	var room: String = h.current_room(host)
	await h.step("host plays the turn", func(): await h.play_turn(host))
	await h.step("the turn hangs and host goes Home", func():
		_fail_turns(host, room, HANGS)
		h.save_turn(host)
		await _until(func() -> bool: return host.api.held == 1)
		h.back(host)
		await _until(func() -> bool: return host.hub() != null)
		host.app._show_home()
		h.check(host.app.mode == "home" and host.app.relay_session.busy(), "host is on Home with the turn still out (at %s)" % host.where())
		await then.call()
		h.check(host.api.held == 1, "the turn was still out")
		host.api.release_held())
	h.check(_took(room) and _posts(host, room) == 1, "the turn arrives with its one request (%d)" % _posts(host, room))
	return room

func _one_hangs_then_a_solo_level() -> void:
	await _begin("one turn hangs, then a solo level")
	var room := await _hang_and_go_home(func(): h.check(not host.app._chapter_open_busy(), "a solo level opens at once"))
	await _confirm_on_open(host, room)
	await h.finish()

func _one_hangs_then_an_invite_link() -> void:
	await _begin("one turn hangs, then an invite link")
	var room := await _hang_and_go_home(func():
		host.app._invite_link_received({"ok": true, "type": ShareCodes.FRIEND, "id": guest.player_id})
		await _until(func() -> bool: return host.app.friends_flow.is_open())
		h.check(host.app.friends_flow.is_open() and host.app.invite_link_pending.is_empty(), "the link opens Friends at once (at %s)" % host.where()))
	h.check(_answered(room), "its reply is kept for its room")
	await h.step("host closes the link's question, then Friends", func():
		for closes in 3:
			if host.app.friends_flow.is_open(): h.back(host)
			await h.frames(5))
	h.check(not host.app.friends_flow.is_open(), "Friends is closed (at %s)" % host.where())
	await h.finish()

## Hosts a room whose first turn is not confirmed and lets the guest join it meanwhile.
func _joined_first() -> String:
	await h.step("host opens the hub", func(): h.open_hub(host))
	await h.step("guest opens the hub", func(): h.open_hub(guest))
	await h.step("host hosts", func(): h.host_room(host))
	var room: String = h.current_room(host)
	var code: String = h.invitation(host)
	await h.step("the turn is not confirmed", func():
		_fail_turns(host, room, OUTAGE)
		await h.take_turn(host), [host])
	await h.step("host leaves", func():
		_fail_turns(host, room, OUTAGE)
		h.back(host), [host])
	await h.step("guest joins", func():
		_fail_turns(host, room, OUTAGE)
		h.join_room(guest, code), [host])
	h.check(h.current_room(guest) == room and not _took(room), "the friend is in before the turn")
	return room

func _friend_can_play(room: String) -> void:
	await h.step("the friend's phone looks", func(): h.nudge(guest))
	await h.step("time passes for the friend", func(): h.elapse(guest))
	h.check(_took(room) and h.current_room(guest) == room and guest.app.relay_session.coordinator.my_turn(), "it is the friend's turn (at %s)" % guest.where())

## Another room is open by the time the turn goes out, so this one is known only from its file.
func _joined_with_another_room_open() -> void:
	await _begin("friend joined first, another room open")
	var room := await _joined_first()
	await h.step("host hosts another", func():
		_fail_turns(host, room, OUTAGE)
		h.host_room(host), [host])
	var other: String = h.current_room(host)
	h.check(other not in ["", room], "another room is open (at %s)" % host.where())
	UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MAX_MS
	await h.step("back online while it is open", func(): host.app.send_unsent_turns(true))
	h.check(h.current_room(host) == other and _took(room), "the turn is sent from there")
	await _friend_can_play(room)
	await h.step("host leaves the other room", func(): h.back(host))
	h.check(not _says_unsent(host, room), "its card says nothing more")
	await _confirm_on_open(host, room)
	await h.finish()

## The app closes at every step of the turn's second way: it is on the phone at each, and taken once.
func _joined_and_closed_at_each_step() -> void:
	for cut: String in ["refused", "room read", "sent again, reply lost"]:
		await _begin("friend joined first, closed: " + cut)
		var room := await _joined_first()
		var reads := func() -> int: return host.api.requests.filter(func(item: Dictionary) -> bool: return item.method == HTTPClient.METHOD_GET and item.path == "/v2/rooms/" + room).size()
		UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MAX_MS
		await h.step("the turn goes again, and the app closes", func():
			var before: int = reads.call()
			if cut == "refused": host.api.faults.append({"kind": "hold", "path": "/v2/rooms/" + room, "method": HTTPClient.METHOD_GET})
			h.nudge(host)
			match cut:
				"refused": await _until(func() -> bool: return host.api.held == 1)
				"room read": await _until(func() -> bool: return reads.call() > before)
				_: await _until(_took.bind(room))
			await h.reopen(host), [host])
		h.check(not _pending(host, room).is_empty(), cut + ": the turn is still on the phone")
		await h.step("host opens the hub again", func(): h.open_hub(host))
		await h.step("the list refreshes", func(): h.nudge(host))
		h.check(_took(room), cut + ": the turn is on the server, from the list alone")
		await _friend_can_play(room)
		await _confirm_on_open(host, room)
	await h.finish()

## The room was on screen when its turn came back, and its line dropped before it could make the new request.
func _joined_while_the_room_was_open() -> void:
	await _begin("friend joined first, room on screen")
	await h.step("host opens the hub", func(): h.open_hub(host))
	await h.step("guest opens the hub", func(): h.open_hub(guest))
	await h.step("host hosts", func(): h.host_room(host))
	var room: String = h.current_room(host)
	var code: String = h.invitation(host)
	var cut_off := {"kind": "drop_before", "path": "/v2/rooms/" + room, "method": HTTPClient.METHOD_GET, "count": 99}
	await h.step("host plays the turn", func(): await h.play_turn(host))
	await h.step("guest joins", func():
		host.api.faults.append(cut_off.duplicate())
		h.join_room(guest, code), [host])
	await h.step("the turn is refused and the line drops", func():
		host.api.faults.append(cut_off.duplicate())
		h.save_turn(host), [host])
	h.check(_pending(host, room).get("held", false), "the room holds the refused turn")
	await h.step("host leaves", func():
		host.api.faults.append(cut_off.duplicate())
		h.back(host), [host])
	UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MAX_MS
	await h.step("the list refreshes", func(): h.nudge(host))
	h.check(_took(room), "the turn is sent from the list")
	await _friend_can_play(room)
	await _confirm_on_open(host, room)
	await h.finish()

## The turn was still on its way when the host went for another room, and the friend was quicker.
func _joined_while_it_was_on_its_way() -> void:
	await _begin("friend joined first, the turn on its way")
	await h.step("host opens the hub", func(): h.open_hub(host))
	await h.step("guest opens the hub", func(): h.open_hub(guest))
	await h.step("host hosts", func(): h.host_room(host))
	var room: String = h.current_room(host)
	var code: String = h.invitation(host)
	await h.step("host plays the turn", func(): await h.play_turn(host))
	await h.step("the turn hangs, host hosts another and the guest joins", func():
		_fail_turns(host, room, HANGS)
		h.save_turn(host)
		await _until(func() -> bool: return host.api.held == 1)
		h.back(host)
		await _until(func() -> bool: return host.hub() != null)
		h.host_room(host)
		await _until(func() -> bool: return h.current_room(host) not in ["", room])
		h.join_room(guest, code)
		await _until(func() -> bool: return h.current_room(guest) == room)
		host.api.release_held())
	h.check(_took(room) and h.current_room(host) not in ["", room], "the turn goes again by itself (at %s)" % host.where())
	await _friend_can_play(room)
	await h.step("host leaves the other room", func(): h.back(host))
	await _confirm_on_open(host, room)
	await h.finish()

## The player opens the room while the list is still making the new request.
func _joined_then_opened_at_once() -> void:
	await _begin("friend joined first, room opened meanwhile")
	var room := await _joined_first()
	UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MAX_MS
	await h.step("the list reads the room, and the player opens it", func():
		host.api.faults.append({"kind": "hold", "path": "/v2/rooms/" + room, "method": HTTPClient.METHOD_GET})
		h.nudge(host)
		await _until(func() -> bool: return host.api.held == 1)
		h.open_room_card(host, room)
		await _until(_took.bind(room))
		h.check(_took(room) and h.current_room(host) == room, "the room opens and sends it (at %s)" % host.where())
		host.api.release_held())
	await h.step("time passes", func(): h.elapse(host))
	h.check(h.server.accepted(room).size() == 1 and host.app.relay_session.coordinator.pending().is_empty(), "the turn is taken once and settled")
	await _friend_can_play(room)
	await h.finish()
