extends "res://tests/test_online_scenarios_unsent.gd"
## The unsent turn through a closed app at every step, an update, another phone
## on the same account, a friend who played on, and a changed account.

func scenarios() -> Array[Callable]:
	return [_killed_at_each_step, _made_before_an_update, _two_phones, _friend_joined_first, _another_account]

func suite_name() -> String:
	return "Online scenarios (unsent turns, restarts)"

## Closes and opens the app right after each step of an unsent turn's way. The
## turn is on the phone at every one, and the server takes it once.
func _killed_at_each_step() -> void:
	for cut: String in ["saved, not sent", "sent, reply lost", "another room open", "sent again, reply out", "sent again, reply noted"]:
		await _begin("closed: " + cut)
		await h.step("host opens the hub", func(): h.open_hub(host))
		await h.step("host hosts", func(): h.host_room(host))
		var room: String = h.current_room(host)
		await h.step("host plays the turn", func(): await h.play_turn(host))
		if cut in ["saved, not sent", "sent, reply lost"]:
			await h.step("the app closes as the turn goes", func():
				_fail_turns(host, room, {"kind": "hold"} if cut == "saved, not sent" else REPLY_LOST)
				h.save_turn(host)
				if cut == "saved, not sent": await _until(func() -> bool: return host.api.held == 1)
				else: await _until(func() -> bool: return h.server.accepted(room).size() == 1)
				await h.reopen(host), [host])
		else:
			await h.step("the turn is not confirmed", func():
				_fail_turns(host, room, OUTAGE)
				h.save_turn(host), [host])
			await h.step("host leaves", func():
				_fail_turns(host, room, OUTAGE)
				h.back(host), [host])
			if cut == "another room open":
				await h.step("host hosts another, and the app closes", func():
					_fail_turns(host, room, OUTAGE)
					h.host_room(host)
					await _until(func() -> bool: return h.current_room(host) not in ["", room])
					await h.reopen(host), [host])
			else:
				UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MS
				await h.step("the turn goes again, and the app closes", func():
					if cut == "sent again, reply out": _fail_turns(host, room, {"kind": "drop_after"})
					h.nudge(host)
					await _until(func() -> bool: return h.server.accepted(room).size() == 1 and (cut == "sent again, reply out" or _answered(room)))
					await h.reopen(host), [host])
		h.check(not _pending(host, room).is_empty(), cut + ": the turn is still on the phone")
		await h.step("host opens the hub again", func(): h.open_hub(host))
		await h.step("the list refreshes", func(): h.nudge(host))
		h.check(h.server.accepted(room).size() == 1, cut + ": the turn is on the server, from the list alone")
		h.check(not _says_unsent(host, room), cut + ": its card says nothing more")
		await _confirm_on_open(host, room)
	await h.finish()

## An update changed the level under a waiting turn: it no longer plays, so it is never sent.
func _made_before_an_update() -> void:
	await _begin("an update between")
	await h.step("host opens the hub", func(): h.open_hub(host))
	var room := await _host_with_turn(OUTAGE)
	await h.step("host hosts another", func(): h.host_room(host))
	await h.step("the app is updated", func():
		host.force_quit()
		var store: RefCounted = Harness.RelayStore.new()
		var scope: String = "relay-room-v2:" + host.player_id + ":" + room
		var saved: Dictionary = store.load_scope(scope).value
		saved.pending.body.recording.final_state_hash = "0".repeat(64)
		saved.pending.body.recording.recording_hash = Recordings.recording_hash(saved.pending.body.recording)
		saved.pending.request_hash = Coordinator._request_hash("turns", saved.pending.body)
		h.check(store.save_scope(scope, saved).ok, "the turn is from before the level changed")
		h.saved_turns.erase(room)
		await h.frames(2)
		host.boot())
	UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MAX_MS
	await h.step("host opens the hub again", func(): h.open_hub(host))
	await h.step("the list refreshes", func(): h.nudge(host))
	h.check(_posts(host, room) == 0 and h.server.accepted(room).is_empty(), "the old turn is never sent")
	h.check(not _says_unsent(host, room), "its card does not promise it")
	h.check(not _pending(host, room).is_empty(), "looking at it changed nothing in the room's file")
	await h.finish()

## The same account on a second phone played the turn meanwhile.
func _two_phones() -> void:
	await _begin("two phones, one account")
	await h.step("host opens the hub", func(): h.open_hub(host))
	var room := await _host_with_turn(OUTAGE)
	var second: Node = h.Device.new("second", h.server)
	second.player_id = host.player_id
	second.device_token = host.device_token
	var answer: Dictionary = h.server.handle(HTTPClient.METHOD_POST, _turns_path(room), host.api.capability_headers(HTTPClient.METHOD_POST, _turns_path(room)) + PackedStringArray(["Authorization: Bearer " + host.device_token, "X-Player-Id: " + host.player_id]), _pending(host, room).body.merged({"idempotency_key": "other-phone-0123456789"}, true))
	second.free()
	h.check(int(answer.get("status", 0)) == 200, "the other phone's turn is taken (%s)" % [answer.get("body")])
	UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MS
	await h.step("the list refreshes", func(): h.nudge(host))
	var posts := _posts(host, room)
	UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MAX_MS
	await h.step("the list refreshes later", func(): h.nudge(host))
	h.check(h.server.accepted(room).size() == 1 and _posts(host, room) == posts, "this phone's turn is refused once and never doubles")
	await h.step("host hosts another room", func(): h.host_room(host))
	h.check(h.current_room(host) not in ["", room], "other rooms are free (at %s)" % host.where())
	await h.finish()

## The friend joined before the first turn arrived: the server wants it as a new
## request, which the list makes, so the friend waits for nobody to open the room.
func _friend_joined_first() -> void:
	await _begin("friend joined before the turn arrived")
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
	var posts := _posts(host, room)
	UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MS
	await h.step("the list refreshes", func(): h.nudge(host))
	h.check(h.server.accepted(room).size() == 1, "the turn arrives from the list alone")
	h.check(_posts(host, room) == posts + 2, "as it was, then as the new request (%d)" % (_posts(host, room) - posts))
	h.check(not _says_unsent(host, room), "the card says nothing more")
	await h.step("the friend's phone looks", func(): h.nudge(guest))
	h.check(guest.app.relay_session.coordinator.my_turn(), "it is the friend's turn (at %s)" % guest.where())
	posts = _posts(host, room)
	UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MAX_MS
	await h.step("the list refreshes later", func(): h.nudge(host))
	h.check(_posts(host, room) == posts, "it is not sent again")
	await _confirm_on_open(host, room)
	await h.step("host leaves again", func(): h.back(host))
	h.check(not _says_unsent(host, room), "the card is back to its own state")
	await h.finish()

## Another account on the phone sends nothing of the first one's, and the first finds its turn again.
func _another_account() -> void:
	await _begin("another account on the phone")
	await h.step("host opens the hub", func(): h.open_hub(host))
	var room := await _host_with_turn(OUTAGE)
	var first := [host.player_id, host.device_token, host.save_path]
	UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MS
	await h.step("the account changes", func(): await h.reinstall(host))
	await h.step("the new account opens the hub", func(): h.open_hub(host))
	h.check(h.server.accepted(room).is_empty() and host.app.relay_session.unsent().rooms_to_send().is_empty(), "nothing of the first account's goes out")
	await h.step("the first account is back", func():
		host.force_quit()
		host.player_id = first[0]
		host.device_token = first[1]
		host.save_path = first[2]
		await h.frames(2)
		host.boot())
	await h.step("host opens the hub again", func(): h.open_hub(host))
	await h.step("the list refreshes", func(): h.nudge(host))
	h.check(h.server.accepted(room).size() == 1, "its turn goes out")
	await h.finish()
